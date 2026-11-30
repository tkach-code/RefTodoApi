# Request-level errors: 400 (unparseable), 404 (unknown route), 405, 415.

# Body that is not valid JSON.
POST {{base_url}}/api/v1/todos
Content-Type: application/json
```
{"title": "Broken",
```
HTTP 400
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.type" == "https://todo.example/problems/bad-request"
jsonpath "$.title" == "Bad Request"
jsonpath "$.status" == 400
jsonpath "$.detail" == "The request body is not valid JSON."
jsonpath "$.instance" == "/api/v1/todos"
jsonpath "$.errors" isEmpty


# Empty body with a JSON content type is not valid JSON.
POST {{base_url}}/api/v1/todos
Content-Type: application/json
HTTP 400
[Asserts]
jsonpath "$.detail" == "The request body is not valid JSON."
jsonpath "$.errors" isEmpty


# Valid JSON, but not an object.
POST {{base_url}}/api/v1/todos
Content-Type: application/json
```
[{"title": "In an array"}]
```
HTTP 400
[Asserts]
jsonpath "$.type" == "https://todo.example/problems/bad-request"
jsonpath "$.detail" == "The request body must be a JSON object."
jsonpath "$.errors" isEmpty

POST {{base_url}}/api/v1/todos
Content-Type: application/json
```
null
```
HTTP 400
[Asserts]
jsonpath "$.detail" == "The request body must be a JSON object."

PUT {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5
Content-Type: application/json
```
"just a string"
```
HTTP 400
[Asserts]
jsonpath "$.detail" == "The request body must be a JSON object."


# Unsupported content types.
POST {{base_url}}/api/v1/todos
Content-Type: text/plain
```
{"title": "Plain text"}
```
HTTP 415
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.type" == "https://todo.example/problems/unsupported-media-type"
jsonpath "$.title" == "Unsupported Media Type"
jsonpath "$.status" == 415
jsonpath "$.detail" == "The content type is not supported."
jsonpath "$.instance" == "/api/v1/todos"

# merge-patch+json is for PATCH only.
POST {{base_url}}/api/v1/todos
Content-Type: application/merge-patch+json
```
{"title": "Merge patch on POST"}
```
HTTP 415

PUT {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5
Content-Type: application/xml
```
<todo><title>XML</title></todo>
```
HTTP 415

# Check order: 415 is reported before the body is parsed.
POST {{base_url}}/api/v1/todos
Content-Type: text/plain
```
not json at all
```
HTTP 415


# Invalid pagination parameters: 400 with one error per parameter, keys in order.
GET {{base_url}}/api/v1/todos?page=0
HTTP 400
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/bad-request"
jsonpath "$.title" == "Bad Request"
jsonpath "$.status" == 400
jsonpath "$.detail" == "The request is malformed."
jsonpath "$.instance" == "/api/v1/todos"
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.page[0]" == "must be an integer greater than or equal to 1"

GET {{base_url}}/api/v1/todos?pageSize=101
HTTP 400
[Asserts]
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.pageSize[0]" == "must be an integer between 1 and 100"

GET {{base_url}}/api/v1/todos?pageSize=0
HTTP 400
[Asserts]
jsonpath "$.errors.pageSize[0]" == "must be an integer between 1 and 100"

GET {{base_url}}/api/v1/todos?page=abc&pageSize=1.5
HTTP 400
[Asserts]
jsonpath "$.instance" == "/api/v1/todos"
jsonpath "$.errors.*" count == 2
jsonpath "$.errors.page[0]" == "must be an integer greater than or equal to 1"
jsonpath "$.errors.pageSize[0]" == "must be an integer between 1 and 100"
body matches /"errors"\s*:\s*\{\s*"page"[^}]*"pageSize"/

GET {{base_url}}/api/v1/todos?page=-1
HTTP 400
[Asserts]
jsonpath "$.errors.page[0]" == "must be an integer greater than or equal to 1"

# page is a 32-bit signed integer in every backend: 2147483647 is the largest valid value.
GET {{base_url}}/api/v1/todos?page=2147483648
HTTP 400
[Asserts]
jsonpath "$.errors.page[0]" == "must be an integer greater than or equal to 1"

GET {{base_url}}/api/v1/todos?page=2147483647&pageSize=100
HTTP 200
[Asserts]
jsonpath "$.page" == 2147483647
jsonpath "$.items" isEmpty
jsonpath "$.totalItems" == 45


# Unknown route under the API.
GET {{base_url}}/api/v1/nothing-here
HTTP 404
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.type" == "https://todo.example/problems/not-found"
jsonpath "$.title" == "Not Found"
jsonpath "$.status" == 404
jsonpath "$.detail" == "The requested resource was not found."
jsonpath "$.instance" == "/api/v1/nothing-here"


# A trailing slash is a different, unknown route.
GET {{base_url}}/api/v1/todos/
HTTP 404
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.detail" == "The requested resource was not found."
jsonpath "$.instance" == "/api/v1/todos/"

GET {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5/
HTTP 404
[Asserts]
jsonpath "$.detail" == "The requested resource was not found."


# Method not allowed on an existing route. Allow lists the route's methods: uppercase,
# alphabetical, separated by ", ".
DELETE {{base_url}}/api/v1/todos
HTTP 405
[Asserts]
header "Allow" == "GET, POST"
header "Content-Type" == "application/problem+json"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.type" == "https://todo.example/problems/method-not-allowed"
jsonpath "$.title" == "Method Not Allowed"
jsonpath "$.status" == 405
jsonpath "$.detail" == "The method is not allowed for this resource."
jsonpath "$.instance" == "/api/v1/todos"

POST {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5
{
  "title": "POST to an item"
}
HTTP 405
[Asserts]
header "Allow" == "DELETE, GET, PATCH, PUT"
jsonpath "$.type" == "https://todo.example/problems/method-not-allowed"
jsonpath "$.instance" == "/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5"
