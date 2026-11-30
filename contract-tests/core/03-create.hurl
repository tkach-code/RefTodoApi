# Create (POST). Every item created here is deleted at the end of the file.

# Full body. Title is trimmed; the id is a UUIDv7; timestamps have exactly 3 decimal places.
POST {{base_url}}/api/v1/todos
{
  "title": "  Water the plants  ",
  "description": "  Especially the ficus.  ",
  "priority": "high",
  "isCompleted": true,
  "dueDate": "2026-12-05"
}
HTTP 201
[Captures]
id: jsonpath "$.id"
location: header "Location"
created_at: jsonpath "$.createdAt"
[Asserts]
header "Content-Type" == "application/json; charset=utf-8"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
header "Location" startsWith "/api/v1/todos/"
jsonpath "$.*" count == 8
jsonpath "$.id" matches /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
jsonpath "$.title" == "Water the plants"
jsonpath "$.description" == "  Especially the ficus.  "
jsonpath "$.priority" == "high"
jsonpath "$.isCompleted" == true
jsonpath "$.dueDate" == "2026-12-05"
jsonpath "$.createdAt" matches /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/
jsonpath "$.updatedAt" matches /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/


# Location is a relative path that leads to the new item, and the stored values
# (including millisecond timestamps) round-trip exactly.
GET {{base_url}}{{location}}
HTTP 200
[Asserts]
jsonpath "$.id" == "{{id}}"
jsonpath "$.title" == "Water the plants"
jsonpath "$.createdAt" == "{{created_at}}"
jsonpath "$.updatedAt" == "{{created_at}}"


# Minimal body: every left-out field takes its default and comes back as an explicit value.
POST {{base_url}}/api/v1/todos
{
  "title": "Minimal"
}
HTTP 201
[Captures]
minimal_id: jsonpath "$.id"
[Asserts]
jsonpath "$.*" count == 8
jsonpath "$.title" == "Minimal"
jsonpath "$.description" == null
jsonpath "$.priority" == "medium"
jsonpath "$.isCompleted" == false
jsonpath "$.dueDate" == null


# Explicit nulls for optional fields are accepted; an empty description is kept as "".
POST {{base_url}}/api/v1/todos
{
  "title": "Explicit nulls",
  "description": null,
  "dueDate": null
}
HTTP 201
[Captures]
nulls_id: jsonpath "$.id"
[Asserts]
jsonpath "$.description" == null
jsonpath "$.dueDate" == null

POST {{base_url}}/api/v1/todos
{
  "title": "Empty description",
  "description": ""
}
HTTP 201
[Captures]
empty_desc_id: jsonpath "$.id"
[Asserts]
jsonpath "$.description" == ""


# A charset parameter on application/json is accepted.
POST {{base_url}}/api/v1/todos
Content-Type: application/json; charset=utf-8
{
  "title": "With charset"
}
HTTP 201
[Captures]
charset_id: jsonpath "$.id"


# Newly created items are the newest, so they come first in the list.
GET {{base_url}}/api/v1/todos?pageSize=1
HTTP 200
[Asserts]
jsonpath "$.items[0].id" == "{{charset_id}}"


# Cleanup.
DELETE {{base_url}}/api/v1/todos/{{id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{minimal_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{nulls_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{empty_desc_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{charset_id}}
HTTP 204
