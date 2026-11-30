# Delete.

POST {{base_url}}/api/v1/todos
{
  "title": "Delete me"
}
HTTP 201
[Captures]
id: jsonpath "$.id"


# 204 with an empty body; X-Backend is still there.
DELETE {{base_url}}/api/v1/todos/{{id}}
HTTP 204
[Asserts]
header "X-Backend" matches /^(dotnet|node|rust|go)$/
body == ""


# Gone afterwards.
GET {{base_url}}/api/v1/todos/{{id}}
HTTP 404
[Asserts]
jsonpath "$.detail" == "Todo item '{{id}}' was not found."


# Deleting again is a 404, not a silent success.
DELETE {{base_url}}/api/v1/todos/{{id}}
HTTP 404
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/not-found"
jsonpath "$.instance" == "/api/v1/todos/{{id}}"


# Invalid id.
DELETE {{base_url}}/api/v1/todos/12345
HTTP 400
[Asserts]
jsonpath "$.errors.id[0]" == "must be a valid UUID"
