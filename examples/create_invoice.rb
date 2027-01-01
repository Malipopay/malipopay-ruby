#!/usr/bin/env ruby
# frozen_string_literal: true

# Example: make an invoice, and record a payment in cash
#
# Usage:
#   MALIPOPAY_API_KEY=your_key ruby examples/create_invoice.rb

require "malipopay"

client = Malipopay::Client.new(
  api_key: ENV.fetch("MALIPOPAY_API_KEY"),
  environment: :uat
)

begin
  # The customer is saved by itself, by phone number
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
  puts "Invoice: #{invoice['data']['invoice_no']}"
  puts "Total: TZS #{invoice['data']['total']}"

  # The customer paid a part in cash
  client.invoices.record_payment(
    invoice_no: invoice['data']['invoice_no'],
    amount: 500_000,
    channel: 'CASH'
  )
rescue Malipopay::Error => e
  puts "Error: #{e.message} (HTTP #{e.http_status})"
end
