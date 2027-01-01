# Error Handling

The Malipopay Ruby SDK uses a structured exception hierarchy so you can rescue specific error types and respond appropriately. All exceptions inherit from `Malipopay::Error`.

## Exception Hierarchy

```
Malipopay::Error (base)
├── Malipopay::AuthenticationError    (HTTP 401 -- invalid or missing API key)
├── Malipopay::PermissionError        (HTTP 403 -- insufficient permissions)
├── Malipopay::NotFoundError          (HTTP 404 -- resource does not exist)
├── Malipopay::ValidationError        (HTTP 422 -- invalid request parameters)
├── Malipopay::RateLimitError         (HTTP 429 -- too many requests)
├── Malipopay::ApiError               (HTTP 5xx -- server-side error)
└── Malipopay::ConnectionError        (network timeout, DNS failure, etc.)
```

## Rescuing Specific Exceptions

### Ordered by Specificity

```ruby
begin
  result = client.payments.collect(
    amount: 50_000,
    currency: 'TZS',
    phoneNumber: '255712345678',
    provider: 'M-Pesa',
    reference: 'ORD-2024-100',
    description: 'Monthly subscription'
  )

  puts "Collection initiated: #{result['reference']}"

rescue Malipopay::AuthenticationError
  # API key is invalid or expired
  puts 'Authentication failed. Rotate your API key at app.malipopay.co.tz'

rescue Malipopay::PermissionError
  # API key lacks permission for this operation
  puts 'Insufficient permissions. Check your API key scopes.'

rescue Malipopay::ValidationError => e
  # The request had invalid fields
  puts "Invalid request: #{e.message}"
  # e.message might say: "phone must be a valid Tanzanian number (255xxxxxxxxx)"

rescue Malipopay::NotFoundError
  puts 'The requested resource was not found.'

rescue Malipopay::RateLimitError
  puts 'Too many requests. Wait before sending more.'

rescue Malipopay::ApiError => e
  # Malipopay server error. The payment may exist: check before sending again
  puts "Server error: #{e.message}"

rescue Malipopay::ConnectionError => e
  # No answer. The payment may exist: check before sending again
  puts "Connection failed: #{e.message}"

rescue Malipopay::Error => e
  # Catch-all for any other SDK error
  puts "Unexpected error: #{e.message}"
end
```

## Exception Properties

Every `Malipopay::Error` includes:

| Property | Type | Description |
|----------|------|-------------|
| `message` | `String` | Human-readable error description |
| `status_code` | `Integer` or `nil` | HTTP status code (`nil` for `ConnectionError`) |

## When a Payment Call Gets No Clear Answer

A `ConnectionError` (timeout or lost connection) or an `ApiError` (5xx, such as a `504`) means "not known". It does not mean that the payment failed: Malipopay may have created it and sent the prompt. Read the payment by its reference, and never send it again:

```ruby
# Your own reference, saved before you call. It is how you find the payment again.
reference = 'ORD-2024-200'

begin
  client.payments.collect(
    reference: reference,
    amount: 75_000,
    currency: 'TZS',
    phoneNumber: '255712345678',
    provider: 'M-Pesa',
    description: 'Order 200'
  )
rescue Malipopay::ConnectionError, Malipopay::ApiError
  # No clear answer. Look it up.
  found = client.payments.search(customerReference: reference)
  # A payment is there (found['data']['docs'] is not empty): follow its status. Do not collect again.
  # Nothing is there yet: look again in a few minutes. Do not send it again.
end
```

Two things make this work:

- **Send your own `reference` with every payment**, unique for each order, and save it before the call. Malipopay stores it as `customerReference`. It is a label for finding the payment; it does not stop a second one.
- **Check the status before you act.** A payment that is still pending can be paid at any moment.

If nothing has appeared after 10 minutes, let a person check the payments in your dashboard before anyone starts a new one.

For a payout, look at its status before you approve or send it again.

## What the SDK Repeats by Itself

Reads are repeated up to 2 times after a 429, a 5xx or a timeout. Calls that create, send or change something are always sent once. [`retries`](./configuration.md#retries) changes the number for reads only.

These are never repeated, because the same request gives the same error:
- `AuthenticationError` (fix your API key)
- `PermissionError` (check your API key scopes)
- `ValidationError` (fix your request)
- `NotFoundError` (the resource doesn't exist)

### Rate Limits

`RateLimitError` has a `retry_after` value in seconds, from the `Retry-After` header. The limit refuses a request before any payment is made, so after that wait you can send a collection again:

```ruby
rescue Malipopay::RateLimitError => e
  wait = e.retry_after || 60
  # Put the order back in your queue and send it after `wait` seconds.
```

On `retry_collection`, a 429 means a prompt is already on its way. Wait for its result.

## Common Errors and Solutions

### AuthenticationError (401)

| Error | Cause | Solution |
|-------|-------|----------|
| "Invalid API key" | The `apiToken` header is wrong or missing | Verify your key at [app.malipopay.co.tz](https://app.malipopay.co.tz) under Settings > API Keys |
| "API key expired" | Key was revoked or rotated | Generate a new key in the dashboard |
| "Unauthorized environment" | Using a production key on UAT or vice versa | Use the correct key for your environment |

### PermissionError (403)

| Error | Cause | Solution |
|-------|-------|----------|
| "Insufficient permissions" | API key lacks required scope | Check key permissions in the dashboard |

### ValidationError (422)

| Error | Cause | Solution |
|-------|-------|----------|
| "phone must be a valid Tanzanian number" | Phone number not in `255xxxxxxxxx` format | Use the full international format: `255712345678` |
| "amount must be greater than 0" | Zero or negative amount | Provide a positive integer amount in TZS |
| "provider is required" | Missing `provider` field | Specify one of: `M-Pesa`, `Airtel Money`, `Mixx`, `Halopesa`, `T-Pesa`, `CRDB`, `NMB` |
| "currency must be TZS" | Unsupported currency | Malipopay currently supports TZS only |

### NotFoundError (404)

| Error | Cause | Solution |
|-------|-------|----------|
| "Payment not found" | Reference doesn't match any payment | Double-check the reference string |
| "Customer not found" | Customer ID doesn't exist | Create the customer first or verify the ID |
| "Invoice not found" | Invoice ID doesn't exist | Check the invoice ID from your records |

### RateLimitError (429)

| Error | Cause | Solution |
|-------|-------|----------|
| "Rate limit exceeded" | Too many API calls in a short period | Wait `retry_after` seconds; batch operations where possible |

### ApiError (5xx)

| Error | Cause | Solution |
|-------|-------|----------|
| "Internal server error" | Temporary server issue | For a payment, check its status by reference first |
| "Service unavailable" | Maintenance or provider downtime | Check [status.malipopay.co.tz](https://status.malipopay.co.tz) for updates |

### ConnectionError

| Error | Cause | Solution |
|-------|-------|----------|
| "Request timed out" | Network latency or server unresponsive | For a payment, check its status by reference first. Then increase `timeout` or check your network |
| "DNS resolution failed" | Cannot resolve the API hostname | Verify your DNS settings and internet connection |

## Logging Errors

Use Ruby's Logger for production error tracking:

```ruby
require 'logger'

logger = Logger.new($stdout)

begin
  result = client.payments.collect(
    amount: 30_000,
    currency: 'TZS',
    phoneNumber: '255622345678',
    provider: 'Halopesa',
    reference: 'ORD-2024-300',
    description: 'Logging example'
  )
rescue Malipopay::Error => e
  logger.error("Malipopay API error: status=#{e.status_code} message=#{e.message}")
  raise
end
```

### Rails Integration

In Rails, errors are automatically logged. You can add custom handling in an initializer or concern:

```ruby
# app/controllers/concerns/malipopay_error_handling.rb
module MalipopayErrorHandling
  extend ActiveSupport::Concern

  included do
    rescue_from Malipopay::AuthenticationError do |e|
      Rails.logger.error("Malipopay auth error: #{e.message}")
      render json: { error: 'Payment service authentication failed' }, status: :service_unavailable
    end

    rescue_from Malipopay::ValidationError do |e|
      render json: { error: e.message }, status: :unprocessable_entity
    end

    rescue_from Malipopay::Error do |e|
      Rails.logger.error("Malipopay error: #{e.class} - #{e.message}")
      render json: { error: 'Payment service error' }, status: :service_unavailable
    end
  end
end
```

## Next Steps

- [Configuration](./configuration.md) -- set the timeout, and what is repeated
- [Payments](./payments.md) -- payment operations that may raise these exceptions
- [Webhooks](./webhooks.md) -- webhook signature verification errors
