# Replace (PUT): strict full replace. Left-out fields are reset to defaults; PUT never creates.

POST {{base_url}}/api/v1/todos
{
  "title": "Original",
  "description": "Original description",
  "priority": "high",
  "isCompleted": true,
  "dueDate": "2026-12-24"
}
HTTP 201
[Captures]
id: jsonpath "$.id"
created_at: jsonpath "$.createdAt"


# Only a title: every other field goes back to its default.
PUT {{base_url}}/api/v1/todos/{{id}}
[Options]
delay: 20
{
  "title": "  Replaced  "
}
HTTP 200
[Asserts]
header "Content-Type" == "application/json; charset=utf-8"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.*" count == 8
jsonpath "$.id" == "{{id}}"
jsonpath "$.title" == "Replaced"
jsonpath "$.description" == null
jsonpath "$.priority" == "medium"
jsonpath "$.isCompleted" == false
jsonpath "$.dueDate" == null
jsonpath "$.createdAt" == "{{created_at}}"
jsonpath "$.updatedAt" != "{{created_at}}"
jsonpath "$.updatedAt" matches /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/


# Full body: every field set.
PUT {{base_url}}/api/v1/todos/{{id}}
{
  "title": "Replaced again",
  "description": "New description",
  "priority": "low",
  "isCompleted": true,
  "dueDate": "2027-01-15"
}
HTTP 200
[Captures]
updated_at: jsonpath "$.updatedAt"
[Asserts]
jsonpath "$.title" == "Replaced again"
jsonpath "$.description" == "New description"
jsonpath "$.priority" == "low"
jsonpath "$.isCompleted" == true
jsonpath "$.dueDate" == "2027-01-15"
jsonpath "$.createdAt" == "{{created_at}}"


# The replacement was stored.
GET {{base_url}}/api/v1/todos/{{id}}
HTTP 200
[Asserts]
jsonpath "$.title" == "Replaced again"
jsonpath "$.dueDate" == "2027-01-15"
jsonpath "$.updatedAt" == "{{updated_at}}"


# Body rules use the same validation as POST: title is required.
PUT {{base_url}}/api/v1/todos/{{id}}
{
  "description": "No title"
}
HTTP 422
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/validation"
jsonpath "$.instance" == "/api/v1/todos/{{id}}"
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.title[0]" == "is required"


# Read-only fields in the body are rejected.
PUT {{base_url}}/api/v1/todos/{{id}}
{
  "id": "{{id}}",
  "title": "With id"
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.id[0]" == "is read-only"


# Unknown id: 404, never an upsert.
PUT {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000
{
  "title": "Ghost"
}
HTTP 404
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/not-found"
jsonpath "$.detail" == "Todo item '01a0f67a-3800-7287-b4be-000000000000' was not found."
jsonpath "$.instance" == "/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000"

GET {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000
HTTP 404


# Check order: the body is validated before the item is looked up (422 beats 404).
PUT {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000
{
  "title": ""
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must not be empty"


# Check order: an invalid id is reported before anything about the body (400 beats 422).
PUT {{base_url}}/api/v1/todos/not-a-uuid
{
  "title": ""
}
HTTP 400
[Asserts]
jsonpath "$.type" == "https://todo.example/problems/bad-request"
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.id[0]" == "must be a valid UUID"


# Cleanup.
DELETE {{base_url}}/api/v1/todos/{{id}}
HTTP 204
