# frozen_string_literal: true

module Malipopay
  # The filters of a list, in the names the server reads. Symbols and strings
  # are both accepted as keys.
  module Filters
    module_function

    # The lists start at the row number in `skip` and do not look at `page`, so
    # asking for page 2 used to return page 1 again. This adds the row that
    # starts the page you asked for. transactions.paginate does read `page`.
    def paged(params)
      sent = params.transform_keys(&:to_s)
      page = sent["page"].to_i
      return sent if page < 2 || sent.key?("skip")

      sent.merge("skip" => (page - 1) * (sent["limit"] || 10).to_i)
    end

    # The server filters on `dateFrom` and `dateTo` and ignores `from` and `to`,
    # so a list for one month held every month. Both names are accepted.
    def dated(params)
      sent = params.transform_keys(&:to_s)
      { "from" => "dateFrom", "to" => "dateTo" }.each do |old, name|
        next unless sent.key?(old)

        value = sent.delete(old)
        sent[name] = value unless sent.key?(name)
      end
      sent
    end
  end
end
