# frozen_string_literal: true

module Malipopay
  module Resources
    class Transactions
      def initialize(http_client)
        @http = http_client
      end

      # List all transactions
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] The server reads no filters here: use paginate
      # @return [Hash] All transactions
      def list(params = {})
        @http.get("/api/v1/transactions", params: params)
      end

      # Get a transaction by ID
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param id [String] Transaction ID
      # @return [Hash] Transaction details
      def get(id)
        @http.get("/api/v1/transactions/#{id}")
      end

      # Search transactions
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] A text search: query, page and limit. To filter
      #   by date or type, use paginate
      # @return [Hash] Search results
      def search(params = {})
        @http.get("/api/v1/transactions/search", params: Filters.paged(params))
      end

      # Walk through the transactions, a page at a time
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] limit, and the filters dateFrom, dateTo, type, search, accountId and more
      # @yield [Hash] Each page. The rows are in ["data"]["docs"]
      # @return [Enumerator] If no block given
      def paginate(params = {})
        return enum_for(:paginate, params) unless block_given?

        params = Filters.dated(params)
        (params["page"] || 1).to_i.step do |page|
          result = @http.get("/api/v1/transactions/pagination", params: params.merge("page" => page))
          break if result.dig("data", "docs").to_a.empty?

          yield result
        end
      end

      # Get tariff information
      # @param params [Hash] amount, provider, category (C2B or B2C) and network (on or off)
      # @return [Hash] Tariff details
      def tariffs(params = {})
        @http.get("/api/v1/transactions/tariffs", params: params)
      end
    end
  end
end
