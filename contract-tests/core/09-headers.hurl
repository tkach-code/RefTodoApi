# Headers present on every response, errors included.

# X-Request-Id is echoed back unchanged.
GET {{base_url}}/api/v1/todos?pageSize=1
X-Request-Id: contract-test-request-0001
HTTP 200
[Asserts]
header "X-Request-Id" == "contract-test-request-0001"
header "X-Backend" matches /^(dotnet|node|rust|go)$/

# ...on errors as well.
GET {{base_url}}/api/v1/todos/not-a-uuid
X-Request-Id: contract-test-request-0002
HTTP 400
[Asserts]
header "X-Request-Id" == "contract-test-request-0002"
header "X-Backend" matches /^(dotnet|node|rust|go)$/

GET {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000
X-Request-Id: contract-test-request-0003
HTTP 404
[Asserts]
header "X-Request-Id" == "contract-test-request-0003"
header "X-Backend" matches /^(dotnet|node|rust|go)$/

POST {{base_url}}/api/v1/todos
X-Request-Id: contract-test-request-0004
{
  "title": ""
}
HTTP 422
[Asserts]
header "X-Request-Id" == "contract-test-request-0004"
header "X-Backend" matches /^(dotnet|node|rust|go)$/

GET {{base_url}}/api/v1/does-not-exist
X-Request-Id: contract-test-request-0005
HTTP 404
[Asserts]
header "X-Request-Id" == "contract-test-request-0005"
header "X-Backend" matches /^(dotnet|node|rust|go)$/

DELETE {{base_url}}/api/v1/todos
X-Request-Id: contract-test-request-0006
HTTP 405
[Asserts]
header "X-Request-Id" == "contract-test-request-0006"
header "X-Backend" matches /^(dotnet|node|rust|go)$/


# Without an incoming X-Request-Id, one is generated and returned.
GET {{base_url}}/api/v1/todos?pageSize=1
HTTP 200
[Asserts]
header "X-Request-Id" exists
header "X-Request-Id" matches /\S+/


# No two responses share a generated request id.
GET {{base_url}}/api/v1/todos?pageSize=1
HTTP 200
[Captures]
first_request_id: header "X-Request-Id"

GET {{base_url}}/api/v1/todos?pageSize=1
HTTP 200
[Asserts]
header "X-Request-Id" != "{{first_request_id}}"
