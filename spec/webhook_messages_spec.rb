# frozen_string_literal: true

require "spec_helper"
require "json"
require "stringio"
require "logger"

# The messages Malipopay really sends, and the guides' own code run on them.
RSpec.describe "webhook messages" do
  root = File.expand_path("..", __dir__)
  # One body per line, exactly as the server builds it, with made-up values.
  bodies = File.readlines(File.join(__dir__, "fixtures/webhooks.jsonl"), chomp: true)
  secret = "whsec_your_secret" # the made-up one in the guides

  let(:verifier) { Malipopay::Webhooks::Verifier.new(secret) }

  define_method(:header) { |body, key = secret| "sha256=#{Malipopay::Webhooks::Verifier.sign(body, key)}" }

  it "covers the six payment and payout events" do
    expect(bodies.map { |body| JSON.parse(body)["event"] }).to eq(
      %w[payment.confirmed payment.failed payment.refunded payout.approved payout.confirmed payout.failed]
    )
  end

  bodies.each do |body|
    context JSON.parse(body)["event"] do
      it "arrives whole, with no data field" do
        event = verifier.construct_event(body, header(body))
        expect(event).to eq(JSON.parse(body))
        expect(event).not_to have_key("data")
      end

      it "is refused when the body was changed" do
        changed = body.sub(/"amount":\d+/, '"amount":9999999')
        expect(changed).not_to eq(body)
        expect { verifier.construct_event(changed, header(body)) }.to raise_error(Malipopay::AuthenticationError)
      end

      it "is refused with a wrong secret" do
        expect { verifier.construct_event(body, header(body, "whsec_other")) }
          .to raise_error(Malipopay::AuthenticationError)
      end
    end
  end

  it "hands over an event this version does not know" do
    body = bodies.first.sub("payment.confirmed", "payment.invented_later")
    expect(verifier.construct_event(body, header(body))["event"]).to eq("payment.invented_later")
  end

  # As much of Sinatra and Rails as the guides' examples use.
  sinatra = Class.new do
    attr_reader :request, :answer

    def initialize(body, signature)
      @request = Struct.new(:body, :env, :headers).new(
        StringIO.new(body), { "HTTP_X_MALIPOPAY_SIGNATURE" => signature }, { "X-Malipopay-Signature" => signature }
      )
      @answer = 200
    end

    def require(*) = nil
    def post(_path, &block) = instance_eval(&block)
    def status(code) = @answer = code
    def json(body) = body
    def halt(code, *) = throw(:halt, @answer = code)
  end

  rails = Class.new(sinatra) do
    def self.skip_before_action(*) = nil
    def head(code) = @answer = { ok: 200, unauthorized: 401 }.fetch(code)
    def render(status:, **) = @answer = { bad_request: 400 }.fetch(status)
  end

  examples = ["README.md", "docs/webhooks.md"].flat_map do |file|
    File.read(File.join(root, file)).scan(/```ruby\n(.*?)```/m).flatten
        .select { |code| code.include?("construct_event(") && !code.include?("your_webhook_secret") }
        .map { |code| [file, code] }
  end
  examples << ["examples/webhook_handler.rb", File.read(File.join(root, "examples/webhook_handler.rb"))]

  it("finds the examples") { expect(examples.size).to eq(4) }

  # The check the guide prints once and its examples use.
  check = File.read(File.join(root, "docs/webhooks.md")).scan(/```ruby\n(.*?)```/m).flatten
              .find { |code| code.start_with?("def paid_in_full?(") }.to_s
  acting = examples.select { |_file, code| code.include?("payment.confirmed") }

  it "finds the examples that act on a payment" do
    expect(acting.size).to eq(4)
    expect(check).not_to be_empty
  end

  # The answer an example gives to one message, and what it printed.
  define_method(:run) do |code, body, signature = header(body)|
    stub_const("ENV", ENV.to_h.merge("MALIPOPAY_API_KEY" => "k", "MALIPOPAY_WEBHOOK_SECRET" => secret))
    said = StringIO.new
    $stdout = said
    app = (code.include?("ApplicationController") ? rails : sinatra).new(body, signature)
    # The merchant's own records.
    app.define_singleton_method(:order_total) { |reference| { "ORDER-1001" => 45_000 }[reference] }
    if app.is_a?(rails)
      order = Struct.new(:total) do
        def mark_as_paid!(**) = nil
        def mark_as_failed!(**) = nil
        def mark_as_refunded!(**) = nil
      end
      stub_const("ApplicationController", rails)
      stub_const("Rails", Struct.new(:logger).new(Logger.new(said)))
      stub_const("Order", Class.new { define_singleton_method(:find_by) { |reference:| order.new(45_000) if reference == "ORDER-1001" } })
      stub_const("Webhooks", Module.new)
      eval(code) # rubocop:disable Security/Eval
      app = Webhooks::MalipopayController.new(body, signature)
      app.create
    else
      app.instance_eval(check)
      begin
        catch(:halt) { app.instance_eval(code.gsub(/^([A-Z_]+) = /) { "#{Regexp.last_match(1).downcase} = " }.gsub("(WEBHOOK_SECRET)", "(webhook_secret)")) }
      rescue Malipopay::AuthenticationError # the README's first example has no rescue
        app.status(401)
      end
    end
    [app.answer, said.string]
  ensure
    $stdout = STDOUT
  end

  examples.each_with_index do |(file, code), index|
    it "the guides' example #{index + 1} runs on a real message (#{file})" do
      bodies.each do |body|
        expect(run(code, body).first).to eq(200)
        expect(run(code, body.sub('"amount":', '"amount":1'), header(body)).first).to eq(401)
      end
      expect(run(code, bodies.first).last).to include("ML00001")
    end
  end

  acting.each_with_index do |(file, code), index|
    it "example #{index + 1} takes a whole payment as paid (#{file})" do
      [{}, { status: "PAID" }, { amount: 50_000 }].each do |fields|
        said = run(code, JSON.parse(bodies.first).merge(fields.transform_keys(&:to_s)).to_json).last
        expect(said).to include("Paid in full: ML00001")
        expect(said).not_to include("Not paid in full")
      end
    end

    it "example #{index + 1} does not take anything less as paid (#{file})" do
      [{ status: "PARTIAL", amount: 20_000 }, { status: "PARTIAL" }, { amount: 44_999 },
       { customerReference: nil }, { customerReference: "ORDER-9999" }].each do |fields|
        status, said = run(code, JSON.parse(bodies.first).merge(fields.transform_keys(&:to_s)).to_json)
        expect(status).to eq(200)
        expect(said).to include("Not paid in full: ML00001")
        expect(said).not_to include("Paid in full")
      end
    end
  end
end
