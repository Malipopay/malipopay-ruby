# frozen_string_literal: true

require "spec_helper"

# Where a call goes, which filters it sends, and how long it waits.
RSpec.describe "requests" do
  # What the server answers on: /api/v<number>/<one of these>. Anything else is
  # a 404. Taken from its own list on 1 January 2027, less what no SDK calls.
  mounted = %w[payment customer invoice product transactions account standard sms]

  paths = Dir[File.expand_path("../lib/malipopay/resources/*.rb", __dir__)].flat_map do |file|
    File.read(file).scan(%r{"(/[^"#]*)}).map { |(path)| [File.basename(file), path] }
  end

  it("finds the calls") { expect(paths.size).to be > 40 }

  paths.each do |file, path|
    it "the server answers on #{path} (#{file})" do
      expect(path).to match(%r{\A/api/v\d+/(#{mounted.join('|')})(/|\z)})
    end
  end

  let(:client) { Malipopay::Client.new(api_key: "test-key") }
  let(:answer) { { success: true, data: {} } }
  let(:sent) { [] }
  let(:waits) { [] }

  before do
    stub_request(:any, /core-prod/).to_return do |request|
      sent << request
      { body: answer.to_json, headers: { "Content-Type" => "application/json" } }
    end
    seen = waits
    allow_any_instance_of(Faraday::Adapter::NetHttp).to receive(:call).and_wrap_original do |original, env|
      seen << env.request.timeout
      original.call(env)
    end
  end

  def query
    sent.last.uri.query_values || {}
  end

  dated = {
    "payments.list" => ->(c, p) { c.payments.list(p) },
    "payments.search" => ->(c, p) { c.payments.search(p) },
    "customers.list" => ->(c, p) { c.customers.list(p) },
    "customers.search" => ->(c, p) { c.customers.search(p) }
  }

  dated.each do |name, call|
    it "#{name} sends dateFrom and dateTo, whichever name you use" do
      wanted = { "dateFrom" => "2027-01-01", "dateTo" => "2027-01-31", "status" => "PAID" }
      [
        { dateFrom: "2027-01-01", dateTo: "2027-01-31", status: "PAID" },
        { from: "2027-01-01", to: "2027-01-31", status: "PAID" },
        { "from" => "2027-01-01", "to" => "2027-01-31", "status" => "PAID" }
      ].each do |mine|
        before = mine.dup
        call.(client, mine)
        expect(query).to eq(wanted)
        expect(mine).to eq(before)
      end
    end

    it "#{name} keeps the new name when both are given" do
      call.(client, { from: "2026-01-01", dateFrom: "2027-01-01" })
      expect(query).to eq("dateFrom" => "2027-01-01")
    end
  end

  dated.merge(
    "invoices.list" => ->(c, p) { c.invoices.list(p) },
    "products.list" => ->(c, p) { c.products.list(p) },
    "transactions.search" => ->(c, p) { c.transactions.search(p) }
  ).each do |name, call|
    it "#{name}: page 2 is page 2" do
      call.(client, { page: 3, limit: 25 })
      expect(query["skip"]).to eq("50")
      call.(client, { "page" => 2 })
      expect(query["skip"]).to eq("10")
      call.(client, { page: 1, limit: 25 })
      expect(query).not_to have_key("skip")
      call.(client, { page: 3, skip: 7 })
      expect(query["skip"]).to eq("7")
    end
  end

  # Each of these used to ask a list or a search with a filter it does not
  # read, and returned whatever came first.
  {
    "GET /api/v1/customer/number/C-1" => ->(c) { c.customers.get_by_number("C-1") },
    "GET /api/v1/customer/phoneNumber/255700000000" => ->(c) { c.customers.get_by_phone("255700000000") },
    "GET /api/v1/invoice/invoice/INV-1" => ->(c) { c.invoices.get_by_number("INV-1") },
    "GET /api/v1/product/product/P-1" => ->(c) { c.products.get_by_number("P-1") },
    "GET /api/v1/transactions/tariffs" => ->(c) { c.transactions.tariffs },
    "GET /api/v1/account/financialPosition" => ->(c) { c.account.financial_position },
    "GET /api/v1/account/incomeStatement" => ->(c) { c.account.income_statement },
    "GET /api/v1/account/generalLedger" => ->(c) { c.account.general_ledger },
    "GET /api/v1/account/trialBalance" => ->(c) { c.account.trial_balance }
  }.each do |wanted, call|
    it "asks #{wanted}" do
      call.(client)
      expect("#{sent.last.method.upcase} #{sent.last.uri.path}").to eq(wanted)
      expect(query).to be_empty
    end
  end

  it "updates a product by the id in the body, as the server reads it" do
    client.products.update("P-1", { name: "Tea" })
    expect("#{sent.last.method.upcase} #{sent.last.uri.path}").to eq("PUT /api/v1/product")
    expect(JSON.parse(sent.last.body)).to eq("productId" => "P-1", "name" => "Tea")
  end

  it "walks through the transactions once, and stops" do
    rows = (1..5).to_a
    stub_request(:get, %r{/api/v1/transactions(/pagination)?\?}).to_return do |request|
      raise "never stops" if (sent << request).size > 9

      asked = request.uri.query_values
      docs = rows[((asked["page"].to_i - 1) * 2), asked["limit"].to_i] || []
      { body: { data: { docs: docs } }.to_json, headers: { "Content-Type" => "application/json" } }
    end
    found = client.transactions.paginate(limit: 2, from: "2027-01-01").map { |page| page["data"]["docs"] }
    expect(found).to eq([[1, 2], [3, 4], [5]])
    expect(sent.map { |request| request.uri.path }.uniq).to eq(["/api/v1/transactions/pagination"])
    expect(query).to include("dateFrom" => "2027-01-01")
  end

  it "waits 30 seconds for a read" do
    client.payments.verify("ML00001")
    expect(waits).to eq([30])
  end

  {
    "payments.collect" => ->(c) { c.payments.collect({ amount: 1000 }) },
    "payments.retry_collection" => ->(c) { c.payments.retry_collection("ML00001") },
    "invoices.update" => ->(c) { c.invoices.update("1", { amount: 1000 }) },
    "sms.send_sms" => ->(c) { c.sms.send_sms({ message: "Hello" }) }
  }.each do |name, call|
    it "#{name} waits 65 seconds, past the server's own 60" do
      call.(client)
      expect(waits).to eq([65])
    end
  end

  it "your own timeout applies to both" do
    mine = Malipopay::Client.new(api_key: "test-key", timeout: 9)
    mine.payments.verify("ML00001")
    mine.payments.collect({ amount: 1000 })
    expect(waits).to eq([9, 9])
  end
end
