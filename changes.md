# changes

What shipped in malipopay-ruby and why, newest first, one entry per merged PR.

## Not released yet · 1.2.0 · A payment is sent once, and repeats no longer crash
**Why.** The hook that runs before a repeat took the wrong arguments, so the first repeat failed with an `ArgumentError` and the merchant never saw the real error. Correcting only that would have made the gem send the same payment up to three times, and each time can put another prompt on the customer's phone.
**What changed.**
- A payment, and every other call that creates, sends or changes something, is sent once. Lists, searches and status checks are repeated twice, which now works.
- `retries` no longer applies to payments; nothing to remove from your code. It sets how often a read is repeated, and nothing else. Our old examples showed it on clients that take payments, where every repeat could be a second payment.
- When a payment call gets no answer, the error says that the payment may exist and that you should check its status by reference before trying again. It is still a `Malipopay::ConnectionError`.
- **The payment statuses are the real ones.** A paid payment is `SUCCESSFUL` or `PAID`. The guides said `completed`, which no payment ever has, so a check for it never saw a paid payment. Look for it in your code.
- The guides no longer advise more retries for payments, and use the real method name `retry_collection`.

## 2026-11-08 · #2 · Release 1.1.1
**Why.** The webhook signature fix (#1) was merged to main but RubyGems still served 1.1.0, so merchants installing the gem kept the bug.
**What changed.** `Malipopay::VERSION` is 1.1.1. The gem's changelog link now points at this file (it pointed at a CHANGELOG.md that never existed).
**Related:** malipopay-ruby#1

## 2026-10-29 · #1 · Accept the sha256= prefix on X-Malipopay-Signature
**Why.** central-api sends `X-Malipopay-Signature: sha256=<hex>`, and the verifier compared the whole header against the bare hex digest, so every genuine webhook failed verification.
**What changed.** The verifier strips an optional `sha256=` prefix before the constant-time compare; a bare hex header still verifies.
**Memory:** ../memory/project_malipopay_webhook_signature.md
