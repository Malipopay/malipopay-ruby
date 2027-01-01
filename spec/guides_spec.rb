# frozen_string_literal: true

# The guides show only calls an API key may make, with fields the server reads.
# The other calls say in their own comment that a key cannot use them.
RSpec.describe 'the guides' do
  root = File.expand_path('..', __dir__)
  closed = {
    'payments' => %w[disburse approve],
    'customers' => %w[create list search],
    'invoices' => %w[update approve_draft],
    'products' => %w[create update],
    'transactions' => %w[list get search paginate],
    'account' => %w[transactions search_transactions]
  }
  not_read = /\b(unitPrice|dueDate|taxRate|invoiceId|customerId|customerName|customer_name|callbackUrl|callback_url|redirectUrl|bankCode|MOBILE_MONEY|expiresIn|paymentUrl)\b/

  Dir[File.join(root, '{README.md,docs/*.md,examples/*.rb}')].each do |file|
    it "#{File.basename(file)} shows only what an API key can do" do
      text = File.read(file, encoding: 'UTF-8')
      blocks = file.end_with?('.md') ? text.scan(/```\w+\n(.*?)```/m).flatten : [text]
      blocks.each do |block|
        closed.each { |resource, methods| expect(block).not_to match(/\.#{resource}\.(#{methods.join('|')})\b/) }
        expect(block).not_to match(not_read)
        expect(block).not_to match(/\bprovider\b/) if block.include?('.collect(')
      end
    end
  end

  closed.each do |resource, methods|
    methods.each do |method|
      it "#{resource}.#{method} says that it needs a dashboard sign-in" do
        source = File.read(File.join(root, "lib/malipopay/resources/#{resource}.rb"))
        before = source[0...source.index(/def #{method}\b/)]
        expect(before[before.rindex("\n\n")..]).to include('not open to API keys yet')
      end
    end
  end
end
