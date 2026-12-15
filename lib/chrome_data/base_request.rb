require "net/http"
require "lolsoap"

module ChromeData
  class BaseRequest
    API_REVISION = '7c'

    # Operations used by this gem; the WSDL must describe all of them
    REQUIRED_OPERATIONS = %w(describeVehicle getDivisions getModels getModelYears getStyles).freeze

    def initialize(attrs={})
      attrs.each do |k, v|
        send "#{k}=", v
      end
    end

    class << self
      # Builds request, sets additional data on request element, makes request,
      # and yields response to given block, which is expected to return an appropriate response
      def request(data, &block)
        request = build_request

        request.body do |b|
          # Set configured account info on builder
          b.accountInfo(
            number: ChromeData.config.account_number,
            secret: ChromeData.config.account_secret,
            country: ChromeData.config.country,
            language: ChromeData.config.language
          )

          # Set additional elements on builder
          data.each do |k, v|
            # Add the key/value pair as an attribute to the request element if that's what it should be,
            # otherwise add it as a sub-element
            # NOTE: This basically mirrors LolSoap::Builder#method_missing
            #       because Builder undefines most methods, including #send
            if b.__type__.has_attribute?(k)
              b.__attribute__ k, v
            else
              b.__tag__ k, v
            end
          end
        end

        # Make the request and pass to block
        block.call make_request(request)
      end

      # Makes request, returns LolSoap::Response
      def make_request(request)
        raw_response = Net::HTTP.start(endpoint_uri.host, endpoint_uri.port) do |http|
          http.request_post(endpoint_uri.path, request.content, request.headers)
        end

        client.response(request, raw_response.body)
      end

      # Builds request, returns LolSoap::Request
      def build_request
        client.request request_name
      end

      def client
        @@client ||= load_wsdl
      end

      def wsdl_body
        client

        @@wsdl_body
      end

      # Fetches the WSDL and builds a LolSoap::Client from it.
      #
      # The client is memoized for the life of the process, so the WSDL
      # is validated first: lolsoap happily parses an error page or an empty body
      # into a WSDL with no operations, and memoizing that would make every request
      # fail with `KeyError: key not found: "getModels"` until the process restarts.
      # Raising here instead means the next request tries the WSDL again.
      def load_wsdl
        response = Net::HTTP.get_response(wsdl_uri)

        unless response.is_a?(Net::HTTPSuccess)
          raise WsdlError, "Could not load WSDL from #{wsdl_uri}: HTTP #{response.code} #{response.message}"
        end

        client = LolSoap::Client.new(response.body.to_s)
        missing_operations = REQUIRED_OPERATIONS - client.wsdl.operations.keys

        if missing_operations.any?
          raise WsdlError, "WSDL from #{wsdl_uri} is missing operations: #{missing_operations.join(', ')}"
        end

        @@wsdl_body = response.body

        client
      end

      def wsdl_uri
        URI("http://services.chromedata.com/Description/#{API_REVISION}?wsdl")
      end

      def endpoint_uri
        @@endpoint_uri ||= URI(client.wsdl.endpoint)
      end

      # Given an element_name and LolSoap::Response, returns an array of Nokogiri::XML::Elements
      def find_elements(element_name, response)
        response.body.xpath(".//x:#{element_name}", 'x' => response.body.namespace.href)
      end

      def request_name
        raise NotImplementedError, '.request_name should be implemented in subclass'
      end
    end
  end
end
