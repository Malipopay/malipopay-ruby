# Configuration

This guide covers all the ways to configure the Malipopay Ruby SDK, from basic client setup to Rails integration.

## Malipopay::Client Options

The `Malipopay::Client.new` constructor accepts the following options:

```ruby
client = Malipopay::Client.new(
  api_key: 'your_api_key',
  environment: :production,   # or :uat
  base_url: nil,              # overrides environment if set
  timeout: nil,               # seconds; nil: 30 for a read, 65 for a payment
  webhook_secret: nil         # for webhook signature verification
)
```

### Options Reference

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `api_key` | `String` | *required* | Your Malipopay API key |
| `environment` | `Symbol` | `:production` | `:production` or `:uat` |
| `base_url` | `String` | `nil` | Custom base URL; overrides `environment` when set |
| `timeout` | `Integer` | 30 for reads, 65 for the rest | How long to wait for an answer, in seconds |
| `retries` | `Integer` | `2` | How often a read is repeated. Payments are always sent once. See [Retries](#retries) |
| `webhook_secret` | `String` | `nil` | HMAC-SHA256 secret for webhook signature verification |

### Environment URLs

| Environment | Base URL |
|-------------|----------|
| `:production` | `https://core-prod.malipopay.co.tz` |
| `:uat` | `https://core-uat.malipopay.co.tz` |

## Symbols vs Strings

The SDK accepts both symbols and strings for the `environment` option. Symbols are the Ruby convention:

```ruby
# Preferred (symbol)
client = Malipopay::Client.new(api_key: key, environment: :uat)

# Also works (string)
client = Malipopay::Client.new(api_key: key, environment: 'uat')
```

The same applies to provider names in payment methods -- you can use either:

```ruby
# Both work
client.payments.collect(provider: 'M-Pesa', ...)
client.payments.collect(provider: :'M-Pesa', ...)
```

## Basic Configuration

### Minimal Setup

```ruby
# Production with defaults (payments wait 65 s and are sent once)
client = Malipopay::Client.new(api_key: ENV['MALIPOPAY_API_KEY'])
```

### UAT for Testing

```ruby
client = Malipopay::Client.new(
  api_key: ENV['MALIPOPAY_UAT_API_KEY'],
  environment: :uat
)
```

### Custom Timeout

```ruby
client = Malipopay::Client.new(
  api_key: ENV['MALIPOPAY_API_KEY'],
  environment: :production,
  timeout: 90     # for every call, reads too
)
```

## Environment Selection

### Automatic Based on RACK_ENV / RAILS_ENV

Tie the Malipopay environment to your application environment:

```ruby
malipopay_env = if ENV['RACK_ENV'] == 'production' || ENV['RAILS_ENV'] == 'production'
                  :production
                else
                  :uat
                end

api_key = if malipopay_env == :production
            ENV.fetch('MALIPOPAY_API_KEY')
          else
            ENV.fetch('MALIPOPAY_UAT_API_KEY')
          end

client = Malipopay::Client.new(
  api_key: api_key,
  environment: malipopay_env
)
```

### Custom Base URL

For proxies or custom routing:

```ruby
client = Malipopay::Client.new(
  api_key: ENV['MALIPOPAY_API_KEY'],
  base_url: 'https://custom-proxy.example.com'
)
```

When `base_url` is set, it takes precedence over the `environment` setting.

## Rails Integration

### Initializer

Create a Rails initializer to configure the client globally:

```ruby
# config/initializers/malipopay.rb

MALIPOPAY_CLIENT = Malipopay::Client.new(
  api_key: Rails.application.credentials.dig(:malipopay, :api_key) ||
           ENV.fetch('MALIPOPAY_API_KEY'),
  environment: Rails.env.production? ? :production : :uat,
  timeout: 90,
  webhook_secret: Rails.application.credentials.dig(:malipopay, :webhook_secret) ||
                  ENV['MALIPOPAY_WEBHOOK_SECRET']
)
```

Then use it anywhere in your Rails app:

```ruby
class PaymentsController < ApplicationController
  def create
    result = MALIPOPAY_CLIENT.payments.collect(
      amount: params[:amount].to_i,
      currency: 'TZS',
      phoneNumber: params[:phone],
      provider: params[:provider],
      reference: "ORD-#{SecureRandom.hex(6).upcase}",
      description: params[:description]
    )

    if result['success']
      render json: { status: 'initiated', reference: result['reference'] }
    else
      render json: { error: result['message'] }, status: :unprocessable_entity
    end
  rescue Malipopay::Error => e
    render json: { error: e.message }, status: :service_unavailable
  end
end
```

### Rails Encrypted Credentials

Store your API keys securely with Rails credentials:

```bash
EDITOR=vim rails credentials:edit
```

Add your Malipopay keys:

```yaml
malipopay:
  api_key: your_production_api_key
  webhook_secret: your_webhook_secret
```

Access them in your initializer:

```ruby
Rails.application.credentials.dig(:malipopay, :api_key)
```

### Per-Environment Credentials

Use Rails environment-specific credentials:

```bash
EDITOR=vim rails credentials:edit --environment development
```

```yaml
# config/credentials/development.yml.enc
malipopay:
  api_key: your_uat_api_key
  webhook_secret: your_uat_webhook_secret
```

```bash
EDITOR=vim rails credentials:edit --environment production
```

```yaml
# config/credentials/production.yml.enc
malipopay:
  api_key: your_production_api_key
  webhook_secret: your_production_webhook_secret
```

## Sinatra Integration

For Sinatra apps, configure the client at the top of your app file:

```ruby
require 'sinatra'
require 'malipopay'

configure do
  set :malipopay, Malipopay::Client.new(
    api_key: ENV.fetch('MALIPOPAY_API_KEY'),
    environment: settings.production? ? :production : :uat
  )
end

post '/payments' do
  result = settings.malipopay.payments.collect(
    amount: params[:amount].to_i,
    currency: 'TZS',
    phoneNumber: params[:phone],
    provider: 'M-Pesa',
    reference: "ORD-#{SecureRandom.hex(6).upcase}",
    description: 'Payment'
  )

  json result
end
```

## Timeout and Retry Settings

### Timeout

How long to wait for an answer, in seconds. After that, the SDK raises `Malipopay::ConnectionError`. Leave it out, and the SDK waits:

- **30 seconds for a read**, such as `list`, `get`, `search` and `verify`.
- **65 seconds for everything that is sent once**: a payment, a payout, a link, an invoice, an SMS. Our server itself gives up after 60 seconds and says so with a `504`. At 65 you still get that answer.

A value you set applies to every call. Do not go under 65 on the client you use for payments:

```ruby
client = Malipopay::Client.new(api_key: key, timeout: 90)
```

**A timeout or a `504` on a payment means "not known".** It does not cancel the payment, and the customer may still get the prompt and pay. Read the payment by its reference, and never send it again: see [Error Handling](./error-handling.md#when-a-payment-call-gets-no-clear-answer).

### Retries

How often a read is repeated by itself. The default is 2, and `0` repeats nothing. Reads are `list`, `get`, `search` and `verify`.

**This never applies to payments.** A payment, a payout, a link, `retry_collection`, an invoice, an SMS and every other call that creates, sends or changes something is sent once, whatever you set.

A repeat happens after a 429, a 5xx (500, 502, 503, 504) or a timeout, with a growing wait in between.

Do not repeat payment calls in your own code either. When an answer is lost, the payment may already exist. Each repeat can make another payment and put another prompt on your customer's phone. Your `reference` does not prevent this. What to do instead is in [Error Handling](./error-handling.md#when-a-payment-call-gets-no-clear-answer).

To repeat reads more often:

```ruby
client = Malipopay::Client.new(api_key: key, retries: 4)
```

Before version 1.2.0 the first repeat failed with an `ArgumentError`, so the real error never reached you. On an older version, set `retries: 0`.

## Security Best Practices

1. **Never hardcode API keys.** Use environment variables or Rails encrypted credentials.

2. **Use `.env` files for local development** (with [dotenv](https://github.com/bkeepers/dotenv)):
   ```ruby
   # Gemfile
   gem 'dotenv-rails', groups: [:development, :test]
   ```

   ```bash
   # .env (add to .gitignore!)
   MALIPOPAY_API_KEY=your_uat_key
   MALIPOPAY_WEBHOOK_SECRET=your_webhook_secret
   ```

3. **Rotate keys regularly.** Generate new keys at [app.malipopay.co.tz](https://app.malipopay.co.tz) and update your credentials store.

4. **Use separate keys per environment.** Never share keys between UAT and production.

## Next Steps

- [Getting Started](./getting-started.md) -- quick start guide
- [Error Handling](./error-handling.md) -- handle errors, and check a payment that got no answer
- [Webhooks](./webhooks.md) -- webhook configuration
- [Payments](./payments.md) -- payment operations
