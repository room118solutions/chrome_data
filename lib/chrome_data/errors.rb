module ChromeData
  class Error < StandardError; end

  # Raised when Chrome Data's WSDL can't be loaded (non-2xx response,
  # or a body that doesn't describe the operations we depend on)
  class WsdlError < Error; end
end
