# Invoices

Bill a customer, and record what they pay you.

## Make an invoice

```ruby
require 'malipopay'

client = Malipopay::Client.new(api_key: ENV.fetch('MALIPOPAY_API_KEY'))

invoice = client.invoices.create(
  type: 'INVOICE',  # leave it out to make a draft
  customer: {
    firstname: 'Juma',
    lastname: 'Bakari',
    phoneNumber: '255712345678'
  },
  items: [
    { name: 'Website', description: 'Website development', quantity: 1, unit_price: 2_000_000, tax_code: 1 },
    { name: 'Hosting', description: 'Hosting, per month', quantity: 12, unit_price: 50_000, tax_code: 1 }
  ],
  due_date: '2027-02-15',
  notes: 'Thank you for your business'
)

puts invoice['data']['invoice_no']
puts invoice['data']['total'] # worked out from the lines
puts invoice['data']['amount_due']
```

| Field | |
| --- | --- |
| `items` | Needed, at least one line |
| `customer` | `firstname`, `lastname`, `phoneNumber` and, if you like, `email` and `business_name`. Without a phone number it is a walk-in customer |
| `type` | `INVOICE`, or `DRAFT`, which is what you get without it |
| `due_date` | Like `2027-02-15`. Without it, an invoice follows your payment terms |
| `invoice_date`, `notes`, `footer`, `currency` | Optional. The currency is `TZS` unless you say otherwise |

Each line:

| Field | |
| --- | --- |
| `name` | Needed. The name of the product or service |
| `description` | Needed. This is the text on the invoice |
| `quantity` | Needed, more than zero |
| `unit_price` | Needed. It includes VAT, unless you add `price_includes_vat` with false |
| `tax_code` | Needed. The tax class: 1 to 5, for A to E |
| `item_code` | The number of a product in your catalogue (`product_no`). **Without it, the line is also saved as a new product in your catalogue**, with this name and price |
| `discount` | Optional, in shillings |

The names are written with `_`: `unit_price`, not `unitPrice`. The server works out the totals and the tax, so you do not send them.

An invoice above the limit your business has set waits for a second person. Its status is then `AWAITING_APPROVAL`.

## Record a payment

For money that did not come through Malipopay, such as cash or a bank transfer. **A payment on the invoice itself, through its own link or payment number, is recorded without you. Do not record it again.**

```ruby
client.invoices.record_payment(
  invoice_no: 'INV-0042',  # or invoice_id
  amount: 500_000,
  channel: 'CASH',
  reference: 'RCPT-001'  # optional
)
```

A part of the amount is fine: the invoice then has `payment_status` `PARTIAL`, and it becomes `PAID` when nothing is left. An amount above what is owed is refused.

## Find invoices

```ruby
# By the id Malipopay gave it
invoice = client.invoices.get('65b2c3d4e5f6a7b8c9d0e1f2')

# By invoice number
by_number = client.invoices.get_by_number('INV-0042')

# The paid ones, page 2
paid = client.invoices.list(
  payment_status: 'PAID',
  page: 2,
  limit: 20
)
```

`list` also filters on `status`, `type` and `invoice_no`.

| Field | Values |
| --- | --- |
| `status` | `CREATED`, `DRAFT`, `AWAITING_APPROVAL`, `APPROVED`, `OPENED`, `VIEWED`, `OVERDUE`, `PAID`, `REJECTED`, `CUSTOMER_REJECTED`, `CANCELLED`, `FAILED` |
| `payment_status` | `UNPAID`, `PARTIAL`, `PAID` |

To hear it when an invoice is paid, use the `invoice.paid` [webhook](./webhooks.md).

## Calls that need a dashboard sign-in

These calls are in the SDK, but the server answers an API key with an error. They need a dashboard sign-in and are not open to API keys yet. Use the [dashboard](https://app.malipopay.co.tz) for now.

| Call | What it does |
| --- | --- |
| `invoices.update` | Change an invoice |
| `invoices.approve_draft` | Turn a draft into an invoice |

## Next

- [Payments](./payments.md): collect from a customer
- [Webhooks](./webhooks.md): hear it when an invoice is paid
