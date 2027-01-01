# Webhooks

Webhooks let you receive real-time notifications when events happen in Malipopay -- a payment was confirmed, a payment failed, a payout arrived, etc. Instead of polling the API, you register a URL and Malipopay sends HTTP POST requests to it.

## How Webhooks Work

1. You register a webhook URL in your Malipopay dashboard at [app.malipopay.co.tz](https://app.malipopay.co.tz) under **Settings > Webhooks**
2. Malipopay generates a **webhook signing secret** for you
3. When an event occurs, Malipopay sends a POST request to your URL with:
   - The event payload as JSON in the request body
   - An `X-Malipopay-Signature` header containing the HMAC-SHA256 signature
4. Your endpoint verifies the signature and processes the event

## Event Types

The name is in `event`:

| Event | When |
| --- | --- |
| `payment.confirmed` | Money arrived. `status` is `SUCCESSFUL` or `PAID`, or `PARTIAL` when only part of the amount has arrived |
| `payment.failed` | A collection failed, was rejected, was cancelled or expired |
| `payment.refunded` | A collection was refunded or reversed, in whole or in part. `amount` is what went back: compare it with what was paid |
| `payout.approved` | A payout was approved. The money has not arrived yet |
| `payout.confirmed` | A payout arrived |
| `payout.failed` | A payout failed |
| `deposit.received` | You added money to your own wallet at a bank. It belongs to no order |
| `invoice.created`, `invoice.updated`, `invoice.paid`, `invoice.cancelled` | An invoice changed. The details are in `invoice` |
| `sms.delivered`, `sms.failed` | An SMS was delivered, or was not |

Nothing is sent while a payment is still waiting or being processed.

### What a message looks like

All fields are at the top level. There is no `data` field.

```json
{
  "timestamp": "20270101091530",
  "reference": "ML00001",
  "customerReference": "ORDER-1001",
  "amount": 45000,
  "merchantAccountId": "DUKA LA ASHA",
  "status": "SUCCESSFUL",
  "type": "CHARGE",
  "customer": {
    "firstname": "Asha",
    "lastname": "Juma",
    "phoneNumber": "255700000001",
    "mno": "Vodacom"
  },
  "transactionId": "MP270101000001",
  "payloadSignature": "de2e4295896f7563046781e041bf8b7ecfd8bbc6808f4366d832f43100e77317",
  "event": "payment.confirmed",
  "service": "Collection",
  "message": "The payment was received.",
  "code": 91000,
  "channel": "MOBILE",
  "collections": [
    {
      "channel": "MOBILE",
      "amount": 45000,
      "provider": "Vodacom"
    }
  ]
}
```

| Field | What it is |
| --- | --- |
| `event` | What happened. Use this to decide what to do |
| `reference` | Malipopay's reference for the payment |
| `customerReference` | Your own reference, when you sent one |
| `status` | The payment's status |
| `amount` | What has been paid so far, or what was sent or refunded. `0` when nothing was paid |
| `type` | The kind of payment, such as `CHARGE` (money in) or `PAYOUT` (money out). It is not the event |
| `message` | One sentence you can show to a person |
| `code` | The outcome as a number, the same for every network. `91051` means that the customer cancelled |
| `channel`, `collections` | Money in only: how it was paid |

### Is the order paid in full?

`payment.confirmed` also comes when only part of the amount has arrived. So check two things before you hand over anything: `status` is `SUCCESSFUL` or `PAID`, and `amount` is at least what the order costs.

```ruby
def paid_in_full?(event)
  total = order_total(event['customerReference']) # from your own records
  paid = %w[SUCCESSFUL PAID].include?(event['status'])
  paid && !total.nil? && event['amount'] >= total
end
```

`order_total` is your own function: what the order costs in your own records. Do not take the price from the message. `amount` is everything that has come in through Malipopay so far, not only the last part. If you also took cash for the order, it is not in `amount`: look at that order yourself.

### If you used version 1.1.0 or older

The old guide told you to read `event['event_type']` and `event['data']`, and to look for names such as `payment.completed`. Malipopay never sent those, so that code never saw a payment. Read `event['event']` instead, and take `reference`, `amount` and `status` from the event itself.

## Sinatra Webhook Endpoint

A lightweight webhook endpoint using Sinatra:

```ruby
require 'sinatra'
require 'json'
require 'malipopay'

WEBHOOK_SECRET = ENV.fetch('MALIPOPAY_WEBHOOK_SECRET')
verifier = Malipopay::Webhooks::Verifier.new(WEBHOOK_SECRET)

post '/webhooks/malipopay' do
  payload = request.body.read
  signature = request.env['HTTP_X_MALIPOPAY_SIGNATURE']

  unless signature
    halt 400, 'Missing signature'
  end

  begin
    event = verifier.construct_event(payload, signature)

    case event['event']
    when 'payment.confirmed'
      # Also comes for a part payment. paid_in_full? is further up in this guide.
      if paid_in_full?(event)
        puts "Paid in full: #{event['reference']}, #{event['amount']}"
        # Update your order in the database. Your own reference is in event['customerReference'].
      else
        puts "Not paid in full: #{event['reference']}, #{event['amount']}, #{event['status']}"
      end

    when 'payment.failed'
      puts "Not paid: #{event['reference']}. #{event['message']}"

    when 'payment.refunded'
      puts "Refunded: #{event['reference']}, TZS #{event['amount']}"

    when 'payout.confirmed'
      puts "Payout arrived: #{event['reference']}"

    when 'payout.failed'
      # Look at the payout before anyone sends it again.
      puts "Payout failed: #{event['reference']}. #{event['message']}"

    else
      puts "Nothing to do for #{event['event']}"
    end

    status 200
    'OK'
  rescue Malipopay::Error => e
    puts "Webhook verification failed: #{e.message}"
    halt 401, 'Invalid signature'
  end
end
```

## Rails Controller Example

A full Rails controller for handling Malipopay webhooks:

```ruby
# app/controllers/webhooks/malipopay_controller.rb
module Webhooks
  class MalipopayController < ApplicationController
    skip_before_action :verify_authenticity_token

    def create
      payload = request.body.read
      signature = request.headers['X-Malipopay-Signature']

      begin
        event = webhook_verifier.construct_event(payload, signature)
        handle_event(event)
        head :ok
      rescue Malipopay::Error => e
        Rails.logger.error("Webhook verification failed: #{e.message}")
        head :unauthorized
      end
    end

    private

    def webhook_verifier
      @webhook_verifier ||= Malipopay::Webhooks::Verifier.new(
        ENV.fetch('MALIPOPAY_WEBHOOK_SECRET')
      )
    end

    def handle_event(event)
      Rails.logger.info("#{event['event']} for #{event['reference']}")

      case event['event']
      when 'payment.confirmed'
        handle_payment_confirmed(event)
      when 'payment.failed'
        find_order(event)&.mark_as_failed!(reason: event['message'])
      when 'payment.refunded'
        find_order(event)&.mark_as_refunded!(amount: event['amount'])
      end
    end

    def handle_payment_confirmed(event)
      order = find_order(event)
      paid = %w[SUCCESSFUL PAID].include?(event['status'])

      # This event also comes when only part of the amount has arrived.
      if paid && order && event['amount'] >= order.total
        order.mark_as_paid!(amount: event['amount'], transaction_id: event['transactionId'])
        Rails.logger.info("Paid in full: #{event['reference']}")
      else
        Rails.logger.warn("Not paid in full: #{event['reference']}, #{event['amount']}, #{event['status']}")
      end
    end

    # The reference you sent with the payment comes back as customerReference.
    def find_order(event)
      Order.find_by(reference: event['customerReference'])
    end
  end
end
```

Add the route in `config/routes.rb`:

```ruby
namespace :webhooks do
  post 'malipopay', to: 'malipopay#create'
end
```

## Signature Verification

Every webhook request includes an `X-Malipopay-Signature` header. The signature is an HMAC-SHA256 hash of the raw request body, signed with your webhook secret.

The `Malipopay::Webhooks::Verifier` handles this for you:

```ruby
verifier = Malipopay::Webhooks::Verifier.new('your_webhook_secret')

# Just verify (returns true/false)
valid = verifier.verify(payload, signature)

# Verify and parse in one step (raises on failure)
event = verifier.construct_event(payload, signature)
```

### Manual Verification

If you need to verify the signature manually without using the SDK:

```ruby
require 'openssl'

def verify_manually(payload, signature, secret)
  expected = OpenSSL::HMAC.hexdigest('SHA256', secret, payload)
  Rack::Utils.secure_compare(expected, signature.delete_prefix('sha256='))
end
```

**Use the body exactly as it arrived.** The signature is over those bytes. A body that was read into an object and written out again can differ in a space or in the order of the fields, and is then refused.

### When you change the webhook secret

If the old and the new secret work side by side for a time, every message carries two signatures:

| Header | Made with |
| --- | --- |
| `X-Malipopay-Signature` | the old secret |
| `X-Malipopay-Signature-New` | the new secret |

After that time there is only `X-Malipopay-Signature`, made with the new secret. The SDK checks the one header you hand it. To change over without losing a message, check `X-Malipopay-Signature` with the secret you have now. If it does not fit and the second header is there, check that one with the same secret. Refuse the message when neither fits.

## Best Practices

1. **Always verify signatures.** Never process a webhook without checking the signature. This prevents spoofed requests.

2. **Return 200 quickly.** Process the event asynchronously if needed (e.g., with Sidekiq or ActiveJob). Malipopay waits 30 seconds for a `2xx` answer. Without one, it sends the same message again, up to 5 times in all: after 1 minute, 5 minutes, 15 minutes and 1 hour.

3. **Handle duplicates.** The same message can arrive more than once. Look at what you already stored before you act. Use `reference`, `event` and `amount` together: one payment can be paid in parts, or confirmed and refunded later, and every message carries the same reference.

   **Two copies can arrive at the same moment.** Then both find nothing stored. Take a lock on the `reference` while you handle a message, or write a unique key of `reference`, `event` and `amount` in the same database transaction as the change to the order.

   **An old message can arrive late.** When a message comes again, it keeps the `timestamp` it was first made with, and that can be more than an hour ago. Store the `timestamp` of the last message you handled for each `reference`, and do not change the order for an older one. Otherwise a late `payment.confirmed` makes a refunded payment look paid.

4. **Handle events you do not know.** New events may be added. The SDK hands them to you with their name in `event`, also when this version does not know them. Keep an `else` branch.

5. **Log everything.** Log the raw payload and the event name for debugging and audit trails.

6. **Use HTTPS.** Your webhook endpoint must be accessible over HTTPS in production.

7. **Process asynchronously in Rails.** Offload heavy work to a background job:

```ruby
def handle_payment_confirmed(event)
  PaymentConfirmedJob.perform_later(event.to_json)
  # Return 200 immediately -- the job checks the status and the amount, and then acts
end
```

## Next Steps

- [Error Handling](./error-handling.md) -- handle webhook verification failures
- [Payments](./payments.md) -- understand the payment flow that triggers webhooks
- [Configuration](./configuration.md) -- client setup
