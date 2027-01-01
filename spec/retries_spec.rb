# frozen_string_literal: true

require "spec_helper"
require "socket"

# What reaches the server when an answer is an error or never comes. A real
# local server counts the requests, because that is what a payer feels: each
# extra request can be another payment prompt.
RSpec.describe "automatic retries" do
  before do
    WebMock.disable_net_connect!(allow_localhost: true)
    allow_any_instance_of(Faraday::Retry::Middleware).to receive(:sleep)
    @seen = Queue.new
    @answer = 502
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new do
      loop { Thread.new(@server.accept) { |socket| serve(socket) } }
    rescue IOError, Errno::EBADF
      nil
    end
  end

  after do
    @thread.kill
    @server.close
    WebMock.disable_net_connect!
  end

  def serve(socket)
    line = socket.gets
    length = 0
    while (header = socket.gets) && header != "\r\n"
      length = header.split(":")[1].to_i if header.downcase.start_with?("content-length:")
    end
    socket.read(length) if length.positive?
    @seen << line
    return sleep(1) if @answer == :never

    unless @answer == :hang_up
      body = '{"success":false,"message":"stub"}'
      socket.write("HTTP/1.1 #{@answer} Stub\r\nContent-Type: application/json\r\n" \
                   "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
    end
  ensure
    socket.close
  end

  def client(**options)
    Malipopay::Client.new(
      api_key: "test-key", base_url: "http://127.0.0.1:#{@server.addr[1]}", timeout: 0.2, **options
    )
  end

  def failure
    yield
    raise "the call was expected to fail"
  rescue Malipopay::Error => e
    e
  end

  # Everything that creates, sends or changes something. retry_collection is a
  # GET, and still sends the payer a new prompt.
  sends_once = {
    "payments.initiate" => ->(c) { c.payments.initiate({ amount: 1 }) },
    "payments.collect" => ->(c) { c.payments.collect({ amount: 1 }) },
    "payments.disburse" => ->(c) { c.payments.disburse({ amount: 1 }) },
    "payments.pay_now" => ->(c) { c.payments.pay_now({ amount: 1 }) },
    "payments.approve" => ->(c) { c.payments.approve({ reference: "X" }) },
    "payments.create_link" => ->(c) { c.payments.create_link({ amount: 1 }) },
    "payments.retry_collection" => ->(c) { c.payments.retry_collection("X") },
    "invoices.record_payment" => ->(c) { c.invoices.record_payment({ amount: 1 }) },
    "sms.send" => ->(c) { c.sms.send_sms({ message: "x" }) }
  }

  context "when the merchant did not set any" do
    sends_once.each do |name, call|
      [500, 502, 503, 429, :never, :hang_up].each do |answer|
        it "sends #{name} once on #{answer}" do
          @answer = answer
          failure { call.call(client) }
          expect(@seen.size).to eq(1)
        end
      end
    end

    [502, 429, :never].each do |answer|
      it "still repeats a read twice on #{answer}" do
        @answer = answer
        failure { client.payments.list }
        expect(@seen.size).to eq(3)
      end
    end

    it "still repeats looking a payment up" do
      failure { client.payments.verify("X") }
      expect(@seen.size).to eq(3)
    end
  end

  context "when the merchant set them" do
    # Our own guides once advised 2, 3 and 5 for payments.
    sends_once.each do |name, call|
      [502, 429, :never, :hang_up].each do |answer|
        it "still sends #{name} once on #{answer}" do
          @answer = answer
          failure { call.call(client(retries: 3)) }
          expect(@seen.size).to eq(1)
        end
      end
    end

    [0, 1, 3].each do |retries|
      it "retries: #{retries} applies to a read" do
        failure { client(retries: retries).payments.list }
        expect(@seen.size).to eq(1 + retries)
      end
    end
  end

  describe "the error" do
    # 1.1.1 raised ArgumentError from its own retry hook and hid the real one.
    it "is the API's own error after repeats, not an ArgumentError" do
      expect(failure { client.payments.list }).to be_a(Malipopay::ApiError)
      expect(failure { client.payments.collect({ amount: 1 }) }).to be_a(Malipopay::ApiError)
    end

    %i[never hang_up].each do |answer|
      it "says the payment may exist when a payment got no answer (#{answer})" do
        @answer = answer
        error = failure { client.payments.collect({ amount: 1 }) }
        expect(error).to be_a(Malipopay::ConnectionError)
        expect(error.message).to include("The payment may exist")
        expect(error.message).to include("check its status by reference before trying again")
      end
    end

    it "does not speak of a payment when an SMS got no answer" do
      @answer = :never
      error = failure { client.sms.send_sms({ message: "x" }) }
      expect(error.message).to include("may have been carried out")
      expect(error.message).not_to match(/payment/i)
    end

    it "does not warn on a read, which changes nothing" do
      @answer = :never
      expect(failure { client(retries: 0).payments.list }.message).not_to include("may")
    end
  end
end
