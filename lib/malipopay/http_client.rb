# frozen_string_literal: true

require "faraday"
require "faraday/retry"
require "json"

module Malipopay
  class HttpClient
    BASE_URLS = {
      production: "https://core-prod.malipopay.co.tz",
      uat: "https://core-uat.malipopay.co.tz"
    }.freeze

    RETRYABLE_STATUS_CODES = [429, 500, 502, 503, 504].freeze

    DEFAULT_READ_RETRIES = 2

    # @param retries [Integer, nil] what the merchant asked for. nil: reads
    #   repeat, everything else is sent once.
    def initialize(api_key:, environment: :production, base_url: nil, timeout: 30, retries: nil)
      @api_key = api_key
      @base_url = base_url || BASE_URLS.fetch(environment.to_sym) do
        raise ArgumentError, "Invalid environment: #{environment}. Use :production or :uat"
      end
      @timeout = timeout
      @retries = retries
    end

    def get(path, params: {})
      execute(:get, path, params: params)
    end

    def post(path, body: {})
      execute(:post, path, body: body)
    end

    def put(path, body: {})
      execute(:put, path, body: body)
    end

    def delete(path, params: {})
      execute(:delete, path, params: params)
    end

    private

    def connection
      @connection ||= Faraday.new(url: @base_url) do |conn|
        conn.request :json
        conn.response :json, content_type: /\bjson$/

        conn.request :retry,
                     max: @retries || DEFAULT_READ_RETRIES,
                     interval: 0.5,
                     interval_randomness: 0.5,
                     backoff_factor: 2,
                     retry_statuses: RETRYABLE_STATUS_CODES,
                     # An empty list sends every decision to retry_if.
                     methods: [],
                     retry_if: ->(env, _exception) { repeat?(env.method, env.url.path) },
                     retry_block: ->(env:, retry_count:, **) {
                       env.request_headers["X-Retry-Count"] = retry_count.to_s
                     }

        conn.headers["apiToken"] = @api_key
        conn.headers["Content-Type"] = "application/json"
        conn.headers["Accept"] = "application/json"
        conn.headers["User-Agent"] = "malipopay-ruby/#{Malipopay::VERSION}"

        conn.options.timeout = @timeout
        conn.options.open_timeout = 10

        conn.adapter Faraday.default_adapter
      end
    end

    # Retries the merchant set apply to every call. Otherwise only reads repeat.
    #
    # A 429 follows the same rule. Nothing is created when the rate limit
    # answers, but it asks for a 60 second wait, so repeating after a second or
    # two only adds refused requests. On retry_collection it means a prompt is
    # already out.
    def repeat?(method, path)
      !@retries.nil? || read?(method, path)
    end

    # Whether a request only reads, so that sending it again changes nothing.
    # The HTTP method is not enough: GET /payment/retry/:reference sends the
    # payer a new prompt.
    def read?(method, path)
      method == :get && !path.include?("/payment/retry/")
    end

    # The error for a request that got no answer and may have been carried out.
    def unanswered(message, method, path)
      return Malipopay::ConnectionError.new(message) if read?(method, path)

      advice = if path.include?("/payment")
                 "The payment may exist: check its status by reference before trying again."
               else
                 "The request may have been carried out: check before trying again."
               end
      Malipopay::ConnectionError.new("#{message}. #{advice}")
    end

    def execute(method, path, params: {}, body: {})
      response = case method
                 when :get
                   connection.get(path) { |req| req.params = params unless params.empty? }
                 when :post
                   connection.post(path, body)
                 when :put
                   connection.put(path, body)
                 when :delete
                   connection.delete(path) { |req| req.params = params unless params.empty? }
                 end

      handle_response(response)
    rescue Faraday::ConnectionFailed => e
      raise unanswered("Connection failed: #{e.message}", method, path)
    rescue Faraday::TimeoutError => e
      raise unanswered("Request timed out: #{e.message}", method, path)
    end

    def handle_response(response)
      case response.status
      when 200..299
        response.body
      when 400
        raise Malipopay::ValidationError.new(
          error_message(response),
          errors: response.body&.dig("errors"),
          http_status: response.status,
          response_body: response.body
        )
      when 401
        raise Malipopay::AuthenticationError.new(
          error_message(response),
          http_status: response.status,
          response_body: response.body
        )
      when 403
        raise Malipopay::PermissionError.new(
          error_message(response),
          http_status: response.status,
          response_body: response.body
        )
      when 404
        raise Malipopay::NotFoundError.new(
          error_message(response),
          http_status: response.status,
          response_body: response.body
        )
      when 422
        raise Malipopay::ValidationError.new(
          error_message(response),
          errors: response.body&.dig("errors"),
          http_status: response.status,
          response_body: response.body
        )
      when 429
        raise Malipopay::RateLimitError.new(
          error_message(response),
          retry_after: response.headers["Retry-After"]&.to_i,
          http_status: response.status,
          response_body: response.body
        )
      else
        raise Malipopay::ApiError.new(
          error_message(response),
          http_status: response.status,
          response_body: response.body
        )
      end
    end

    def error_message(response)
      body = response.body
      if body.is_a?(Hash)
        body["message"] || body["error"] || "API error (#{response.status})"
      else
        "API error (#{response.status})"
      end
    end
  end
end
