#!/usr/bin/env ruby
# frozen_string_literal: true

# Example: Webhook handler for Malipopay events
#
# This example uses Sinatra. Install it with:
#   gem install sinatra
#
# Usage:
#   MALIPOPAY_API_KEY=your_key MALIPOPAY_WEBHOOK_SECRET=your_secret ruby examples/webhook_handler.rb

require "json"
require "sinatra"
require "malipopay"

client = Malipopay::Client.new(
  api_key: ENV.fetch("MALIPOPAY_API_KEY"),
  webhook_secret: ENV.fetch("MALIPOPAY_WEBHOOK_SECRET")
)

# True when the whole order is paid. The list stands in for your own records:
# what each order costs.
def paid_in_full?(event)
  total = { "ORDER-1001" => 45_000 }[event["customerReference"]]
  paid = %w[SUCCESSFUL PAID].include?(event["status"])
  paid && !total.nil? && event["amount"] >= total
end

post "/webhooks/malipopay" do
  payload = request.body.read
  signature = request.env["HTTP_X_MALIPOPAY_SIGNATURE"]

  begin
    event = client.webhooks.construct_event(payload, signature)

    case event["event"]
    when "payment.confirmed"
      # Also comes when only part of the amount has arrived.
      if paid_in_full?(event)
        puts "Paid in full: #{event['reference']}, #{event['amount']}"
      else
        puts "Not paid in full: #{event['reference']}, #{event['amount']}, #{event['status']}"
      end
    when "payment.failed"
      puts "Not paid: #{event['reference']}. #{event['message']}"
    when "payment.refunded"
      puts "Refunded: #{event['reference']}, #{event['amount']}"
    when "payout.confirmed"
      puts "Payout arrived: #{event['reference']}"
    when "payout.failed"
      puts "Payout failed: #{event['reference']}. #{event['message']}"
    else
      puts "Nothing to do for #{event['event']}"
    end

    status 200
    { received: true }.to_json
  rescue Malipopay::AuthenticationError => e
    status 401
    { error: e.message }.to_json
  rescue JSON::ParserError
    status 400
    { error: "Invalid payload" }.to_json
  end
end
