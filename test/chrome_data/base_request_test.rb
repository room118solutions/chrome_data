require_relative '../minitest_helper'

describe ChromeData::BaseRequest do
  include WsdlCassette

  def reset_wsdl!
    %i(@@client @@wsdl_body @@endpoint_uri).each do |var|
      ChromeData::BaseRequest.remove_class_variable var if ChromeData::BaseRequest.class_variable_defined? var
    end
  end

  def stub_wsdl_response(klass, code, message, body)
    response = klass.new('1.1', code, message)
    response.stubs(:body).returns(body)

    Net::HTTP.stubs(:get_response).returns(response)
  end

  before { reset_wsdl! }
  after  { reset_wsdl! }

  describe '.client' do
    it 'builds a client that knows every required operation' do
      use_wsdl_cassette do
        operations = ChromeData::BaseRequest.client.wsdl.operations.keys

        _(ChromeData::BaseRequest::REQUIRED_OPERATIONS - operations).must_be_empty
      end
    end

    it 'raises WsdlError when the WSDL request is unsuccessful' do
      stub_wsdl_response Net::HTTPServiceUnavailable, '503', 'Service Unavailable', '<html><body>Service Unavailable</body></html>'

      error = _ { ChromeData::BaseRequest.client }.must_raise ChromeData::WsdlError
      _(error.message).must_match(/HTTP 503 Service Unavailable/)
    end

    it 'raises WsdlError when a successful response is not a usable WSDL' do
      ['', nil, '<html><body>Down for maintenance</body></html>'].each do |body|
        stub_wsdl_response Net::HTTPOK, '200', 'OK', body

        error = _ { ChromeData::BaseRequest.client }.must_raise ChromeData::WsdlError
        _(error.message).must_match(/missing operations: .*getModels/)
      end
    end

    it 'does not memoize a bad WSDL, so a later request recovers' do
      stub_wsdl_response Net::HTTPOK, '200', 'OK', ''

      _ { ChromeData::Model.build_request }.must_raise ChromeData::WsdlError

      Net::HTTP.unstub(:get_response)

      use_wsdl_cassette do
        _(ChromeData::Model.build_request).must_be_instance_of LolSoap::Request
      end
    end
  end
end
