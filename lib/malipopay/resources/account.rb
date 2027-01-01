# frozen_string_literal: true

module Malipopay
  module Resources
    class Account
      def initialize(http_client)
        @http = http_client
      end

      # List all account transactions
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] The server reads no filters here: it returns the whole report
      # @return [Hash] Paginated list of account transactions
      def transactions(params = {})
        @http.get("/api/v1/account/allTransaction", params: params)
      end

      # Does not search yet: it returns every account transaction.
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] Not read
      # @return [Hash] Search results
      def search_transactions(params = {})
        @http.get("/api/v1/account/allTransaction", params: params)
      end

      # Get account reconciliation data
      # @param params [Hash] The server reads no filters here: it returns the whole report
      # @return [Hash] Reconciliation data
      def reconciliation(params = {})
        @http.get("/api/v1/account/reconciliation", params: params)
      end

      # Get financial position report
      # @param params [Hash] The server reads no filters here: it returns the whole report
      # @return [Hash] Financial position data
      def financial_position(params = {})
        @http.get("/api/v1/account/financialPosition", params: params)
      end

      # Get income statement
      # @param params [Hash] The server reads no filters here: it returns the whole report
      # @return [Hash] Income statement data
      def income_statement(params = {})
        @http.get("/api/v1/account/incomeStatement", params: params)
      end

      # Get general ledger
      # @param params [Hash] The server reads no filters here: it returns the whole report
      # @return [Hash] General ledger data
      def general_ledger(params = {})
        @http.get("/api/v1/account/generalLedger", params: params)
      end

      # Get trial balance
      # @param params [Hash] The server reads no filters here: it returns the whole report
      # @return [Hash] Trial balance data
      def trial_balance(params = {})
        @http.get("/api/v1/account/trialBalance", params: params)
      end
    end
  end
end
