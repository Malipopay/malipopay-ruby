# frozen_string_literal: true

module Malipopay
  module Resources
    class Customers
      def initialize(http_client)
        @http = http_client
      end

      # Create a new customer
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] Customer parameters (firstname, lastname, phoneNumber, email)
      # @return [Hash] Created customer
      def create(params)
        @http.post("/api/v1/customer", body: params)
      end

      # List all customers
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] Query parameters (page, limit, etc.)
      # @return [Hash] Paginated list of customers
      def list(params = {})
        @http.get("/api/v1/customer", params: Filters.paged(Filters.dated(params)))
      end

      # Get a customer by ID
      # @param id [String] Customer ID
      # @return [Hash] Customer details
      def get(id)
        @http.get("/api/v1/customer/#{id}")
      end

      # Get a customer by customer number
      # @param number [String] Customer number
      # @return [Hash] Customer details
      def get_by_number(number)
        @http.get("/api/v1/customer/number/#{number}")
      end

      # Get a customer by phone number
      # @param phone [String] Phone number
      # @return [Hash] Customer details
      def get_by_phone(phone)
        @http.get("/api/v1/customer/phoneNumber/#{phone}")
      end

      # Search customers
      # Needs a dashboard sign-in, not open to API keys yet.
      # @param params [Hash] Search parameters
      # @return [Hash] Search results
      def search(params = {})
        @http.get("/api/v1/customer/search", params: Filters.paged(Filters.dated(params)))
      end

      # Check a phone number: gives the name the network has for it
      # @param params [Hash] phoneNumber
      # @return [Hash] The customer
      def verify_customer(params)
        @http.post("/api/v1/customer/verify", body: params)
      end
    end
  end
end
