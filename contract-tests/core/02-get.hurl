# Get one todo item by id (seed data).

# Every field present, exact values and formats.
GET {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-8dc448864fa5
HTTP 200
[Asserts]
header "Content-Type" == "application/json; charset=utf-8"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.*" count == 8
jsonpath "$.id" == "01a0f67a-3800-7287-b4be-8dc448864fa5"
jsonpath "$.title" == "Buy groceries"
jsonpath "$.description" == "Milk, eggs, bread, coffee and some fruit."
jsonpath "$.priority" == "low"
jsonpath "$.isCompleted" == true
jsonpath "$.dueDate" == "2026-10-04"
jsonpath "$.createdAt" == "2026-10-01T08:00:00.000Z"
jsonpath "$.updatedAt" == "2026-10-02T10:00:00.000Z"


# Empty optional fields are explicit nulls, never left out.
GET {{base_url}}/api/v1/todos/01a0f7fb-a869-778e-8eb5-01d697e1f396
HTTP 200
[Asserts]
jsonpath "$.*" count == 8
jsonpath "$.title" == "Renew passport"
jsonpath "$.description" == null
jsonpath "$.dueDate" == null
jsonpath "$.priority" == "medium"
jsonpath "$.isCompleted" == false
jsonpath "$.createdAt" == "2026-10-01T15:01:00.137Z"


# Trailing zero in milliseconds is kept: .74 -> ".740Z".
GET {{base_url}}/api/v1/todos/01a11484-b0b4-7411-be35-b103396a139f
HTTP 200
[Asserts]
jsonpath "$.createdAt" == "2026-10-07T04:00:02.740Z"
jsonpath "$.updatedAt" == "2026-10-07T04:00:02.740Z"


# Unknown id: 404 Problem Details.
GET {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000
HTTP 404
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.type" == "https://todo.example/problems/not-found"
jsonpath "$.title" == "Not Found"
jsonpath "$.status" == 404
jsonpath "$.detail" == "Todo item '01a0f67a-3800-7287-b4be-000000000000' was not found."
jsonpath "$.instance" == "/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000"
jsonpath "$.errors" not exists


# UUIDs are case-insensitive. Responses always use the canonical lowercase form.
GET {{base_url}}/api/v1/todos/01A0F67A-3800-7287-B4BE-8DC448864FA5
HTTP 200
[Asserts]
jsonpath "$.id" == "01a0f67a-3800-7287-b4be-8dc448864fa5"

GET {{base_url}}/api/v1/todos/01A0F67A-3800-7287-B4BE-000000000000
HTTP 404
[Asserts]
jsonpath "$.detail" == "Todo item '01a0f67a-3800-7287-b4be-000000000000' was not found."
jsonpath "$.instance" == "/api/v1/todos/01A0F67A-3800-7287-B4BE-000000000000"


# Only the canonical 8-4-4-4-12 form is a valid id (no braces, no missing hyphens).
GET {{base_url}}/api/v1/todos/01a0f67a38007287b4be8dc448864fa5
HTTP 400
[Asserts]
jsonpath "$.errors.id[0]" == "must be a valid UUID"


# instance is the path exactly as sent: percent-encoding is kept, not decoded.
GET {{base_url}}/api/v1/todos/abc%20def
HTTP 400
[Asserts]
jsonpath "$.instance" == "/api/v1/todos/abc%20def"
jsonpath "$.errors.id[0]" == "must be a valid UUID"


# Id that is not a UUID: 400 with errors.id.
GET {{base_url}}/api/v1/todos/not-a-uuid
HTTP 400
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/bad-request"
jsonpath "$.title" == "Bad Request"
jsonpath "$.status" == 400
jsonpath "$.detail" == "The request is malformed."
jsonpath "$.instance" == "/api/v1/todos/not-a-uuid"
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.id" count == 1
jsonpath "$.errors.id[0]" == "must be a valid UUID"
