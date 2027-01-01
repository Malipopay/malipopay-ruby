# SMS

The `sms` resource lets you send transactional and promotional SMS messages to Tanzanian phone numbers. You can send single messages, bulk messages to multiple recipients, and schedule messages for future delivery.

## Sending a Single SMS

```ruby
sms = client.sms.send_sms(
  phoneNumber: '255712345678',
  message: 'Your payment of TZS 50,000 has been confirmed. Reference: ORD-2024-100. Thank you for shopping with us!',
  sender: 'MALIPOPAY'
)

if sms['success']
  puts "SMS sent: #{sms['data']}"
else
  puts "Failed: #{sms['message']}"
end
```

### With Error Handling

```ruby
begin
  sms = client.sms.send_sms(
    phoneNumber: '255754321098',
    message: 'Dear Amina, your invoice INV-2024-042 of TZS 3,746,500 is due on 15 March 2024. Pay via M-Pesa to avoid late fees.',
    sender: 'ACME'
  )

  puts "Message delivered: #{sms['data']}"
rescue Malipopay::ValidationError => e
  puts "Invalid request: #{e.message}"
rescue Malipopay::Error => e
  puts "SMS error: #{e.message}"
end
```

## Bulk SMS

Send one message to many people:

```ruby
bulk = client.sms.send_bulk(
  sender: 'ACME',
  phoneNumber: ['255712345678', '255754321098', '255622345678'],
  message: 'Reminder: Our office will be closed on Monday 1st January for the New Year holiday. Happy New Year from ACME Ltd!'
)

puts 'Bulk SMS accepted' if bulk['success']
```

The message can have up to 255 characters. To send each person their own text, call `send_sms` once for each of them.

## Scheduling SMS

Schedule a message with `schedule`. Give the time in `date`, in ISO 8601 format:

```ruby
scheduled = client.sms.schedule(
  sender: 'ACME',
  phoneNumber: ['255712345678'],
  message: 'Reminder: Your subscription of TZS 15,000 is due tomorrow. Pay now via M-Pesa to avoid interruption.',
  date: '2027-03-15T09:00:00+03:00'
)

puts 'SMS scheduled' if scheduled['success']
```

## Sender IDs

The `sender` field controls what appears as the sender on the recipient's phone. This is the name or short code displayed instead of a phone number.

| Sender ID | Description |
|-----------|-------------|
| `MALIPOPAY` | Default Malipopay sender ID |
| Custom (e.g., `ACME`) | Your registered brand name |

### Registering a Custom Sender ID

Custom sender IDs must be registered and approved in your Malipopay dashboard:

1. Go to [app.malipopay.co.tz](https://app.malipopay.co.tz) > **Settings > SMS > Sender IDs**
2. Click **Request New Sender ID**
3. Enter your desired sender name (up to 11 characters, alphanumeric)
4. Submit for approval -- this typically takes 24-48 hours

> **Note:** TCRA regulations in Tanzania require sender IDs to be registered. Unregistered sender IDs will be replaced with a default numeric sender.

## SMS Character Limits

Standard SMS messages have a 160-character limit per segment. Messages longer than 160 characters are split into multiple segments and reassembled on the recipient's device:

| Length | Segments | Effective Characters per Segment |
|--------|----------|----------------------------------|
| 1--160 | 1 | 160 |
| 161--306 | 2 | 153 (7 bytes used for concatenation header) |
| 307--459 | 3 | 153 |

Billing is per segment. Keep messages concise to minimize costs.

## Complete Example: Payment Confirmation SMS

A common pattern is sending an SMS after a successful payment webhook:

```ruby
# In your Sinatra/Rails webhook handler
post '/webhooks/malipopay' do
  # ... verify signature (see Webhooks guide) ...

  event = verifier.construct_event(payload, signature)

  phone = event.dig('customer', 'phoneNumber')
  # paid_in_full? is in the Webhooks guide: this event also comes for a part payment.
  if event['event'] == 'payment.confirmed' && phone && paid_in_full?(event)
    client.sms.send_sms(
      sender: 'ACME',
      phoneNumber: phone,
      message: "Payment confirmed! TZS #{event['amount']} received for #{event['customerReference']}. " \
               "Reference: #{event['reference']}. Thank you!"
    )
  end

  status 200
end
```

## Next Steps

- [Payments](./payments.md) -- collect payments that trigger SMS notifications
- [Webhooks](./webhooks.md) -- automate SMS sending from webhook events
- [Error Handling](./error-handling.md) -- handle SMS delivery failures
- [Configuration](./configuration.md) -- set the timeout, and what is repeated
