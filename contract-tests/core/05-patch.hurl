# Partial update (PATCH): JSON Merge Patch (RFC 7396).
# Left out = unchanged; value = set; null = clear (description, dueDate only).

POST {{base_url}}/api/v1/todos
{
  "title": "Patch me",
  "description": "Some description",
  "priority": "high",
  "isCompleted": false,
  "dueDate": "2026-12-31"
}
HTTP 201
[Captures]
id: jsonpath "$.id"
created_at: jsonpath "$.createdAt"


# One field changes; every other field stays as it was.
PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/merge-patch+json
[Options]
delay: 20
```
{"isCompleted": true}
```
HTTP 200
[Captures]
updated_at_1: jsonpath "$.updatedAt"
[Asserts]
header "Content-Type" == "application/json; charset=utf-8"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.*" count == 8
jsonpath "$.id" == "{{id}}"
jsonpath "$.title" == "Patch me"
jsonpath "$.description" == "Some description"
jsonpath "$.priority" == "high"
jsonpath "$.isCompleted" == true
jsonpath "$.dueDate" == "2026-12-31"
jsonpath "$.createdAt" == "{{created_at}}"
jsonpath "$.updatedAt" != "{{created_at}}"


# null clears the optional fields. Plain application/json means the same as merge-patch.
PATCH {{base_url}}/api/v1/todos/{{id}}
{
  "description": null,
  "dueDate": null
}
HTTP 200
[Asserts]
jsonpath "$.*" count == 8
jsonpath "$.title" == "Patch me"
jsonpath "$.description" == null
jsonpath "$.dueDate" == null
jsonpath "$.priority" == "high"
jsonpath "$.isCompleted" == true


# Title is trimmed on PATCH too; other values are set.
PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/merge-patch+json
```
{"title": "  Patched title  ", "priority": "low", "dueDate": "2027-02-01", "description": "Back again"}
```
HTTP 200
[Asserts]
jsonpath "$.title" == "Patched title"
jsonpath "$.priority" == "low"
jsonpath "$.dueDate" == "2027-02-01"
jsonpath "$.description" == "Back again"
jsonpath "$.isCompleted" == true


# An empty patch changes no field but still updates updatedAt.
GET {{base_url}}/api/v1/todos/{{id}}
HTTP 200
[Captures]
updated_at_before_empty: jsonpath "$.updatedAt"

PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/merge-patch+json
[Options]
delay: 20
```
{}
```
HTTP 200
[Asserts]
jsonpath "$.title" == "Patched title"
jsonpath "$.description" == "Back again"
jsonpath "$.priority" == "low"
jsonpath "$.isCompleted" == true
jsonpath "$.dueDate" == "2027-02-01"
jsonpath "$.createdAt" == "{{created_at}}"
jsonpath "$.updatedAt" != "{{updated_at_before_empty}}"


# null on required fields is a 422; every failing field is reported, keys in order.
PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/merge-patch+json
```
{"title": null, "priority": null, "isCompleted": null}
```
HTTP 422
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/validation"
jsonpath "$.title" == "Validation Failed"
jsonpath "$.status" == 422
jsonpath "$.detail" == "One or more fields are invalid."
jsonpath "$.instance" == "/api/v1/todos/{{id}}"
jsonpath "$.errors.*" count == 3
jsonpath "$.errors.isCompleted[0]" == "must not be null"
jsonpath "$.errors.priority[0]" == "must not be null"
jsonpath "$.errors.title[0]" == "must not be null"
body matches /"errors"\s*:\s*\{\s*"isCompleted"[^}]*"priority"[^}]*"title"/


# Field rules on PATCH match POST.
PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/merge-patch+json
```
{"dueDate": "2026-02-30", "title": "   ", "done": true}
```
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 3
jsonpath "$.errors.done[0]" == "is not a recognized field"
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"
jsonpath "$.errors.title[0]" == "must not be empty"


# A rejected patch changed nothing.
GET {{base_url}}/api/v1/todos/{{id}}
HTTP 200
[Asserts]
jsonpath "$.title" == "Patched title"
jsonpath "$.dueDate" == "2027-02-01"


# Unknown id.
PATCH {{base_url}}/api/v1/todos/01a0f67a-3800-7287-b4be-000000000000
Content-Type: application/merge-patch+json
```
{"title": "Ghost"}
```
HTTP 404
[Asserts]
jsonpath "$.type" == "https://todo.example/problems/not-found"
jsonpath "$.detail" == "Todo item '01a0f67a-3800-7287-b4be-000000000000' was not found."


# Unsupported content type (e.g. JSON Patch, which this API does not speak).
PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/json-patch+json
```
[{"op": "replace", "path": "/title", "value": "x"}]
```
HTTP 415
[Asserts]
header "Content-Type" == "application/problem+json"
jsonpath "$.type" == "https://todo.example/problems/unsupported-media-type"
jsonpath "$.title" == "Unsupported Media Type"
jsonpath "$.status" == 415
jsonpath "$.detail" == "The content type is not supported."
jsonpath "$.instance" == "/api/v1/todos/{{id}}"


# Cleanup.
DELETE {{base_url}}/api/v1/todos/{{id}}
HTTP 204
