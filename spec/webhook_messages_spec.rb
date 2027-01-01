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

  examples.each_with_index do |(file, code), index|
    it "the guides' example #{index + 1} runs on a real message (#{file})" do
      stub_const("ENV", ENV.to_h.merge("MALIPOPAY_API_KEY" => "k", "MALIPOPAY_WEBHOOK_SECRET" => secret))

      run = lambda do |body, signature|
        said = StringIO.new
        $stdout = said
        app = (code.include?("ApplicationController") ? rails : sinatra).new(body, signature)
        if app.is_a?(rails)
          stub_const("ApplicationController", rails)
          stub_const("Rails", Struct.new(:logger).new(Logger.new(said)))
          stub_const("Order", Class.new { def self.find_by(*) = nil })
          stub_const("Webhooks", Module.new)
          eval(code) # rubocop:disable Security/Eval
          app = Webhooks::MalipopayController.new(body, signature)
          app.create
        else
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

      bodies.each do |body|
        expect(run.(body, header(body)).first).to eq(200)
        expect(run.(body.sub('"amount":', '"amount":1'), header(body)).first).to eq(401)
      end
      expect(run.(bodies.first, header(bodies.first)).last).to include("ML00001")
    end
  end
end
