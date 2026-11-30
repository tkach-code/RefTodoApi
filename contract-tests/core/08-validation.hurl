# Body validation (422). Exact messages; one message per field (the first rule that fails);
# `errors` keys in ordinal (code point) order. Lengths count Unicode code points.
# Long strings: A200/A201 = "a" x 200/201, E200/E201 = emoji x 200/201, D2000/D2001 = "d" x 2000/2001.

# --- title -------------------------------------------------------------------

POST {{base_url}}/api/v1/todos
{}
HTTP 422
[Asserts]
header "Content-Type" == "application/problem+json"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.type" == "https://todo.example/problems/validation"
jsonpath "$.title" == "Validation Failed"
jsonpath "$.status" == 422
jsonpath "$.detail" == "One or more fields are invalid."
jsonpath "$.instance" == "/api/v1/todos"
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.title" count == 1
jsonpath "$.errors.title[0]" == "is required"

POST {{base_url}}/api/v1/todos
{
  "title": null
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must not be null"

POST {{base_url}}/api/v1/todos
{
  "title": 123
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must be a string"

POST {{base_url}}/api/v1/todos
{
  "title": ["a list"]
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must be a string"

POST {{base_url}}/api/v1/todos
{
  "title": ""
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must not be empty"

# Whitespace only is empty after trimming.
POST {{base_url}}/api/v1/todos
{
  "title": "   \t  "
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must not be empty"

POST {{base_url}}/api/v1/todos
{
  "title": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must be at most 200 characters"

# 200 characters is the limit and is accepted.
POST {{base_url}}/api/v1/todos
{
  "title": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
}
HTTP 201
[Captures]
a200_id: jsonpath "$.id"

# Length is checked after trimming: 200 characters plus surrounding spaces is accepted.
POST {{base_url}}/api/v1/todos
{
  "title": "   aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa   "
}
HTTP 201
[Captures]
a200_trim_id: jsonpath "$.id"
[Asserts]
jsonpath "$.title" == "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

# Code points, not UTF-16 units: 200 emoji (400 UTF-16 units) are accepted, 201 are not.
POST {{base_url}}/api/v1/todos
{
  "title": "😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀"
}
HTTP 201
[Captures]
e200_id: jsonpath "$.id"
[Asserts]
jsonpath "$.title" == "😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀"

POST {{base_url}}/api/v1/todos
{
  "title": "😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀😀"
}
HTTP 422
[Asserts]
jsonpath "$.errors.title[0]" == "must be at most 200 characters"


# --- description -------------------------------------------------------------

POST {{base_url}}/api/v1/todos
{
  "title": "Long description",
  "description": "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.description[0]" == "must be at most 2000 characters"

POST {{base_url}}/api/v1/todos
{
  "title": "Max description",
  "description": "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
}
HTTP 201
[Captures]
d2000_id: jsonpath "$.id"

POST {{base_url}}/api/v1/todos
{
  "title": "Numeric description",
  "description": 42
}
HTTP 422
[Asserts]
jsonpath "$.errors.description[0]" == "must be a string"


# --- priority ----------------------------------------------------------------

POST {{base_url}}/api/v1/todos
{
  "title": "Bad priority",
  "priority": "urgent"
}
HTTP 422
[Asserts]
jsonpath "$.errors.priority[0]" == "must be one of: low, medium, high"

# Case-sensitive.
POST {{base_url}}/api/v1/todos
{
  "title": "Upper-case priority",
  "priority": "HIGH"
}
HTTP 422
[Asserts]
jsonpath "$.errors.priority[0]" == "must be one of: low, medium, high"

POST {{base_url}}/api/v1/todos
{
  "title": "Numeric priority",
  "priority": 1
}
HTTP 422
[Asserts]
jsonpath "$.errors.priority[0]" == "must be one of: low, medium, high"

POST {{base_url}}/api/v1/todos
{
  "title": "Null priority",
  "priority": null
}
HTTP 422
[Asserts]
jsonpath "$.errors.priority[0]" == "must not be null"


# --- isCompleted -------------------------------------------------------------

POST {{base_url}}/api/v1/todos
{
  "title": "String flag",
  "isCompleted": "true"
}
HTTP 422
[Asserts]
jsonpath "$.errors.isCompleted[0]" == "must be a boolean"

POST {{base_url}}/api/v1/todos
{
  "title": "Numeric flag",
  "isCompleted": 1
}
HTTP 422
[Asserts]
jsonpath "$.errors.isCompleted[0]" == "must be a boolean"

POST {{base_url}}/api/v1/todos
{
  "title": "Null flag",
  "isCompleted": null
}
HTTP 422
[Asserts]
jsonpath "$.errors.isCompleted[0]" == "must not be null"


# --- dueDate -----------------------------------------------------------------

POST {{base_url}}/api/v1/todos
{
  "title": "Wrong date order",
  "dueDate": "31-12-2026"
}
HTTP 422
[Asserts]
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"

POST {{base_url}}/api/v1/todos
{
  "title": "Impossible date",
  "dueDate": "2026-02-30"
}
HTTP 422
[Asserts]
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"

POST {{base_url}}/api/v1/todos
{
  "title": "Date with time",
  "dueDate": "2026-12-31T00:00:00Z"
}
HTTP 422
[Asserts]
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"

POST {{base_url}}/api/v1/todos
{
  "title": "Unpadded date",
  "dueDate": "2026-1-5"
}
HTTP 422
[Asserts]
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"

POST {{base_url}}/api/v1/todos
{
  "title": "Numeric date",
  "dueDate": 20261231
}
HTTP 422
[Asserts]
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"

# Leap day is a real date.
POST {{base_url}}/api/v1/todos
{
  "title": "Leap day",
  "dueDate": "2028-02-29"
}
HTTP 201
[Captures]
leap_id: jsonpath "$.id"
[Asserts]
jsonpath "$.dueDate" == "2028-02-29"


# --- unknown and read-only fields --------------------------------------------

POST {{base_url}}/api/v1/todos
{
  "title": "Unknown field",
  "done": true
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 1
jsonpath "$.errors.done[0]" == "is not a recognized field"

# Field names are case-sensitive: "Title" is unknown, so "title" is also missing.
POST {{base_url}}/api/v1/todos
{
  "Title": "Wrong case"
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 2
jsonpath "$.errors.Title[0]" == "is not a recognized field"
jsonpath "$.errors.title[0]" == "is required"

POST {{base_url}}/api/v1/todos
{
  "title": "Read-only fields",
  "id": "01a0f67a-3800-7287-b4be-8dc448864fa5",
  "createdAt": "2026-01-01T00:00:00.000Z",
  "updatedAt": "2026-01-01T00:00:00.000Z"
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 3
jsonpath "$.errors.createdAt[0]" == "is read-only"
jsonpath "$.errors.id[0]" == "is read-only"
jsonpath "$.errors.updatedAt[0]" == "is read-only"


# --- many errors at once: all reported, ordinal key order ("Z" < "d" < "i" ...) ---

POST {{base_url}}/api/v1/todos
{
  "title": "",
  "priority": "urgent",
  "isCompleted": "no",
  "dueDate": "tomorrow",
  "description": 7,
  "done": true,
  "Zeta": 1,
  "id": "x"
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 8
jsonpath "$.errors.Zeta[0]" == "is not a recognized field"
jsonpath "$.errors.description[0]" == "must be a string"
jsonpath "$.errors.done[0]" == "is not a recognized field"
jsonpath "$.errors.dueDate[0]" == "must be a valid date in YYYY-MM-DD format"
jsonpath "$.errors.id[0]" == "is read-only"
jsonpath "$.errors.isCompleted[0]" == "must be a boolean"
jsonpath "$.errors.priority[0]" == "must be one of: low, medium, high"
jsonpath "$.errors.title[0]" == "must not be empty"
body matches /"errors"\s*:\s*\{\s*"Zeta"[^}]*"description"[^}]*"done"[^}]*"dueDate"[^}]*"id"[^}]*"isCompleted"[^}]*"priority"[^}]*"title"/


# Key order is by Unicode code point, not UTF-16 code unit: U+FF5E ("～") sorts before
# U+1F600 ("😀"), although in UTF-16 the emoji's first unit (0xD83D) is smaller.
# JSON string escaping is not part of the contract, so both raw and \u-escaped keys are accepted.
POST {{base_url}}/api/v1/todos
{
  "title": "Code point order",
  "😀": 1,
  "～": 2
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 2
jsonpath "$.errors['😀'][0]" == "is not a recognized field"
jsonpath "$.errors['～'][0]" == "is not a recognized field"
body matches /(?i)"errors"\s*:\s*\{\s*"(～|\\uff5e)"[^}]*"(😀|\\ud83d\\ude00)"/


# Integer-like keys follow the same code point order ("10" < "9"), not numeric order.
POST {{base_url}}/api/v1/todos
{
  "title": "Numeric keys",
  "9": true,
  "10": true
}
HTTP 422
[Asserts]
jsonpath "$.errors.*" count == 2
body matches /"errors"\s*:\s*\{\s*"10"[^}]*"9"/


# A rejected request stored nothing: still exactly the items created above, on top.
GET {{base_url}}/api/v1/todos?pageSize=5
HTTP 200
[Asserts]
jsonpath "$.totalItems" == 50
jsonpath "$.items[0].id" == "{{leap_id}}"
jsonpath "$.items[1].id" == "{{d2000_id}}"
jsonpath "$.items[2].id" == "{{e200_id}}"


# Cleanup.
DELETE {{base_url}}/api/v1/todos/{{a200_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{a200_trim_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{e200_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{d2000_id}}
HTTP 204

DELETE {{base_url}}/api/v1/todos/{{leap_id}}
HTTP 204
