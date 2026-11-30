# Gateway only: API key check (Kong key-auth). Run WITHOUT the global X-API-Key header;
# requests send it explicitly from {{api_key}} where needed.

# No key: 401 Problem Details produced by the gateway, never reaching a backend.
GET {{base_url}}/api/v1/todos
HTTP 401
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" not exists
jsonpath "$.type" == "https://todo.example/problems/unauthorized"
jsonpath "$.title" == "Unauthorized"
jsonpath "$.status" == 401
jsonpath "$.detail" == "A valid API key is required."
jsonpath "$.instance" == "/api/v1/todos"
jsonpath "$.*" count == 5


# Wrong key: the same 401 (no hint whether the key or its absence was the problem).
GET {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5
X-API-Key: not-the-right-key
HTTP 401
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" not exists
jsonpath "$.type" == "https://todo.example/problems/unauthorized"
jsonpath "$.detail" == "A valid API key is required."
jsonpath "$.instance" == "/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5"


# Writes are protected as well.
POST {{base_url}}/api/v1/todos
{
  "title": "Sneaky"
}
HTTP 401


# Right key: through to a backend.
GET {{base_url}}/api/v1/todos?pageSize=1
X-API-Key: {{api_key}}
HTTP 200
[Asserts]
header "X-Backend" matches /^(dotnet|node|rust|go)$/
header "X-Request-Id" exists


# The gateway's own errors carry a request id too.
GET {{base_url}}/api/v1/todos
X-Request-Id: gateway-auth-test-0001
HTTP 401
[Asserts]
header "X-Request-Id" == "gateway-auth-test-0001"


# API descriptions need no key.
GET {{base_url}}/openapi/dotnet.json
HTTP 200
[Asserts]
jsonpath "$.openapi" startsWith "3."

GET {{base_url}}/openapi/node.json
HTTP 200
[Asserts]
jsonpath "$.openapi" startsWith "3."

GET {{base_url}}/openapi/rust.json
HTTP 200
[Asserts]
jsonpath "$.openapi" startsWith "3."

GET {{base_url}}/openapi/go.json
HTTP 200
[Asserts]
jsonpath "$.openapi" startsWith "3."
