# Changelog

## 1.2.0 (not released yet)

### Changed

- **A payment is sent once.** Every call that creates, sends or changes something is sent once. Lists, searches and status checks are repeated twice after a 429, a 5xx or a timeout.
- `retries` no longer applies to payments; nothing to remove from your code. It sets how often a read is repeated, and nothing else.
- When a payment call gets no answer, the error now says that the payment may exist and that you should check its status by reference before trying again. The error is still a `Malipopay::ConnectionError`.
- **A payment waits 65 seconds for an answer, and a read 30.** Our server gives up after 60 seconds, so 30 was too short to hear what happened to a payment. A `timeout` you set yourself still applies to every call.

### Fixed

- **The `ArgumentError` is gone.** In 1.1.1 the first repeat after an error crashed with "wrong number of arguments", so you never saw the real error.
- **Webhooks: the event's name is in `event`, and every field is at the top level.** The guide described a message that Malipopay never sent, with the details in `data` and names such as `payment.completed`. Code written from that guide never saw a payment. Read `event['event']`, `event['reference']`, `event['amount']` and `event['status']`. The names are `payment.confirmed`, `payment.failed`, `payment.refunded`, `payout.approved`, `payout.confirmed`, `payout.failed` and a few more in the [guide](docs/webhooks.md#event-types). An event this version does not know is handed to you too. The signature check has not changed.
- **The SMS calls work.** They went to an address the server does not have, so every one of them failed.
- **Date filters work.** The server ignored the names we sent, so a list for one month held every month, and totals made from it were wrong. The SDK now sends `dateFrom` and `dateTo`. You can still write `from` and `to`.
- **`page` works.** The server starts a list at a row number and does not look at `page`, so page 2 was page 1 again. The SDK now works out the row.
- **These calls ask for what their name says.** Before, they asked for a list with a filter that the server ignored, and returned whatever came first: `customers.get_by_number`, `customers.get_by_phone`, `invoices.get_by_number`, `products.get_by_number`, `transactions.tariffs`, and the account reports `financial_position`, `income_statement`, `general_ledger` and `trial_balance`.
- **`transactions.paginate` stops at the end.** It asked for the same full list again and again. It now reads one page at a time, and accepts `dateFrom`, `dateTo` and `type`. The rows are in `page["data"]["docs"]`.
- `products.update` went to an address the server does not have.

### Not working yet

- `account.search_transactions`. It returns every account transaction.

### Guides

- **Invoices: the guides and examples now use the names the server reads.** They said `unitPrice`, `dueDate`, `taxRate`, a customer id and `invoiceId`. The server does not read those, so it refuses an invoice made from the old guide. Use `unit_price`, `tax_code`, `due_date` and a `customer` with a phone number, and `invoice_no` to record a payment. Look for the old names in your code.
- **Calls that an API key cannot make yet are marked.** Sending money out, approvals, lists of customers and transactions, and a few more need a dashboard sign-in. The server answers a key with an error. They are listed in the [README](README.md#calls-that-need-a-dashboard-sign-in) and in each call's own comment.
- Fields that the server does not read are gone from the payment examples, such as `provider`, `currency` and `callbackUrl`. The network comes from the phone number, and the webhook address from your dashboard.
- **Check the status and the amount before you hand over anything.** `payment.confirmed` also comes when only part of the amount has arrived. Every example now does both checks, and compares with the price in your own records. Look for this in your code.
- The webhook guide says which header carries which signature while you change the webhook secret.
- **The payment statuses are the real ones.** A paid payment is `SUCCESSFUL` or `PAID`. The guides said `completed`, which no payment ever has, so a check for it never saw a paid payment. The status is in `result["data"]["status"]`.
- The payer's number is `phoneNumber`. The guides said `phone`, which the server does not read. The SMS examples now use the fields the server reads too: `sender`, `phoneNumber`, `message` and `date`.
- Calls that the SDK does not have are gone from the guides.

## 1.1.1 and older

See the [releases](https://github.com/Malipopay/malipopay-ruby/releases).
