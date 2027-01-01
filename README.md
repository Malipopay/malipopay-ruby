# Malipopay Ruby SDK

Official Ruby SDK for the [Malipopay](https://malipopay.co.tz) payment platform (Tanzania).

## Installation

Add to your Gemfile:

```ruby
gem "malipopay"
```

Then run:

```bash
bundle install
```

Or install directly:

```bash
gem install malipopay
```

## Quick Start

```ruby
require "malipopay"

client = Malipopay::Client.new(
  api_key: "your_api_token",
  environment: :production  # or :uat for testing
)
```

## Configuration

| Option           | Default       | Description                          |
|------------------|---------------|--------------------------------------|
| `api_key`        | *required*    | Your Malipopay API token             |
| `environment`    | `:production` | `:production` or `:uat`              |
| `base_url`       | `nil`         | Override the base URL                |
| `timeout`        | 30 for reads, 65 for payments | How long to wait for an answer, in seconds |
| `retries`        | `2`           | How often a read is repeated (default 2). A payment is always sent once |
| `webhook_secret` | `nil`         | Secret for verifying webhook events  |

## Resources

### Payments

```ruby
# Collect from a phone
payment = client.payments.collect(
  description: 'Order #1234',
  amount: 10_000,
  phoneNumber: '255712345678',
  reference: 'ORDER-1234'  # your own, so you can find the payment again
)

# What is the payment's status?
status = client.payments.verify('ML00001')

# Find it by your own reference
found = client.payments.search(customerReference: 'ORDER-1234')

# A page where the customer pays
link = client.payments.create_link(amount: 25_000, phoneNumber: '255712345678')
```

Amounts are whole shillings. Every field is in the [payments guide](docs/payments.md).

### Customers

```ruby
# The name the network has for a number
customer = client.customers.verify_customer(phoneNumber: '255712345678')

# A customer you have
known = client.customers.get_by_phone('255712345678')
```

A customer is saved by itself when you collect from a number or make an invoice for one.

### Invoices

```ruby
invoice = client.invoices.create(
  type: 'INVOICE',
  customer: {
    firstname: 'John',
    lastname: 'Doe',
    phoneNumber: '255712345678'
  },
  items: [
    { name: 'Web development', description: 'Web development', quantity: 1, unit_price: 500_000, tax_code: 1 }
  ],
  due_date: '2027-05-01'
)

# Cash, or a transfer that did not come through Malipopay
client.invoices.record_payment(
  invoice_no: 'INV-0042',
  amount: 500_000,
  channel: 'CASH'
)
```

Every field is in the [invoice guide](docs/invoices.md).

### Products and tariffs

```ruby
products = client.products.list()
product = client.products.get('64a1b2c3d4e5f6a7b8c9d0e1')

# What a payment of this size costs
tariffs = client.transactions.tariffs(
  amount: 50_000,
  provider: 'Vodacom',
  category: 'C2B',
  network: 'on'
)
```

### Account

```ruby
client.account.reconciliation
client.account.financial_position
client.account.income_statement
client.account.general_ledger
client.account.trial_balance
```

These calls take no filters: they return the whole report.

### Calls that need a dashboard sign-in

These calls are in the SDK, but the server answers an API key with an error. They need a dashboard sign-in and are not open to API keys yet. Use the [dashboard](https://pay.malipopay.co.tz) for now.

| Call | What it does |
| --- | --- |
| `payments.disburse` | Send money out |
| `payments.approve` | Approve a payout |
| `customers.create` | Add a customer |
| `customers.list` | List your customers |
| `customers.search` | Search your customers |
| `invoices.update` | Change an invoice |
| `invoices.approve_draft` | Turn a draft into an invoice |
| `products.create` | Add a product |
| `products.update` | Change a product |
| `transactions.list` | List transactions |
| `transactions.get` | One transaction |
| `transactions.search` | Search transactions |
| `transactions.paginate` | Transactions of a period |
| `account.transactions` | Account transactions |
| `account.search_transactions` | Search account transactions |

### SMS

```ruby
# Send a single SMS
client.sms.send_sms(
  sender: "Malipopay",
  phoneNumber: "255712345678",
  message: "Your payment of TZS 10,000 has been received."
)

# Send one message to many people
client.sms.send_bulk(
  sender: "Malipopay",
  phoneNumber: ["255712345678", "255798765432"],
  message: "Our office is closed on Monday."
)

# Schedule an SMS
client.sms.schedule(
  sender: "Malipopay",
  phoneNumber: ["255712345678"],
  message: "Reminder: Your invoice is due tomorrow.",
  date: "2026-04-15T09:00:00Z"
)
```

### References

```ruby
banks = client.references.banks
currencies = client.references.currencies
countries = client.references.countries
institutions = client.references.institutions
business_types = client.references.business_types
```

## Webhooks

```ruby
client = Malipopay::Client.new(
  api_key: "your_api_token",
  webhook_secret: "whsec_your_secret"
)

# In your webhook endpoint (e.g., Sinatra, Rails controller)
payload = request.body.read
signature = request.headers["X-Malipopay-Signature"]

event = client.webhooks.construct_event(payload, signature)

case event["event"]
when "payment.confirmed"
  # Also comes for a part payment. order_total is yours: what the order costs in your own records.
  total = order_total(event["customerReference"])
  if %w[SUCCESSFUL PAID].include?(event["status"]) && total && event["amount"] >= total
    puts "Paid in full: #{event["reference"]}, #{event["amount"]}"
  else
    puts "Not paid in full: #{event["reference"]}, #{event["amount"]}, #{event["status"]}"
  end
when "payment.failed"
  puts "Not paid: #{event["reference"]}. #{event["message"]}"
end
```

## Error Handling

```ruby
begin
  client.payments.collect(amount: 10_000, phoneNumber: "255712345678")
rescue Malipopay::AuthenticationError => e
  # Invalid API key (401)
rescue Malipopay::PermissionError => e
  # Insufficient permissions (403)
rescue Malipopay::NotFoundError => e
  # Resource not found (404)
rescue Malipopay::ValidationError => e
  # Invalid parameters (400/422)
  puts e.errors
rescue Malipopay::RateLimitError => e
  # Rate limited (429) - wait e.retry_after seconds
rescue Malipopay::ApiError => e
  # Server error (5xx). A payment may exist: check its status by reference first
rescue Malipopay::ConnectionError => e
  # No answer. A payment may exist: check its status by reference first
end
```

## Environments

| Environment  | Base URL                              |
|-------------|---------------------------------------|
| Production  | `https://core-prod.malipopay.co.tz`   |
| UAT         | `https://core-uat.malipopay.co.tz`    |

## Requirements

- Ruby >= 3.0
- Faraday ~> 2.0

## License

MIT License - Copyright (c) 2026 [Lockwood Technology Ltd](https://lockwood.co.tz)


---

## See Also

| SDK | Install |
|-----|---------|
| [Node.js](https://github.com/Malipopay/malipopay-node) | `npm install malipopay` |
| [Python](https://github.com/Malipopay/malipopay-python) | `pip install malipopay` |
| [PHP](https://github.com/Malipopay/malipopay-php) | `composer require malipopay/malipopay-php` |
| [Java](https://github.com/Malipopay/malipopay-java) | Maven / Gradle |
| [.NET](https://github.com/Malipopay/malipopay-dotnet) | `dotnet add package Malipopay` |
| [Ruby](https://github.com/Malipopay/malipopay-ruby) | `gem install malipopay` |

[API Reference](https://developers.malipopay.co.tz) | [OpenAPI Spec](https://github.com/Malipopay/malipopay-openapi) | [Test Scenarios](https://github.com/Malipopay/malipopay-sdk-tests)

