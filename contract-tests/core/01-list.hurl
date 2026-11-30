# List todo items with pagination.
# Runs first, against the untouched seed (db/init/02-seed.sql): 45 items, newest first.
# Run `make db-reset` if an earlier failed run left extra items behind.

# Default page: 20 newest items, full shape of the first one.
GET {{base_url}}/api/v1/todos
HTTP 200
[Asserts]
header "Content-Type" == "application/json; charset=utf-8"
header "X-Backend" matches /^(dotnet|node|rust|go)$/
jsonpath "$.page" == 1
jsonpath "$.pageSize" == 20
jsonpath "$.totalItems" == 45
jsonpath "$.totalPages" == 3
jsonpath "$.items" count == 20
jsonpath "$.*" count == 5
jsonpath "$.items[0].*" count == 8
jsonpath "$.items[0].id" == "01a13894-eb0c-7257-92bd-7a09608b5a49"
jsonpath "$.items[0].title" == "Archive old project files"
jsonpath "$.items[0].description" == "Ask about the wisdom tooth."
jsonpath "$.items[0].priority" == "high"
jsonpath "$.items[0].isCompleted" == false
jsonpath "$.items[0].dueDate" == "2026-10-21"
jsonpath "$.items[0].createdAt" == "2026-10-14T04:04:06.028Z"
jsonpath "$.items[0].updatedAt" == "2026-10-14T04:04:06.028Z"
jsonpath "$.items[1].id" == "01a13713-7aa3-7491-b311-a39a90e05896"
jsonpath "$.items[1].description" == null
jsonpath "$.items[18].id" == "01a11d88-bf4a-7799-a3df-602cf43f33e6"
jsonpath "$.items[19].id" == "01a11c07-4ee1-7ca5-a82c-3707651e5457"
jsonpath "$.items[19].dueDate" == null


# Second page continues exactly where the first ended.
# Item 25 has created_at .74 in Postgres: it must come back as ".740Z".
GET {{base_url}}/api/v1/todos?page=2
HTTP 200
[Asserts]
jsonpath "$.page" == 2
jsonpath "$.pageSize" == 20
jsonpath "$.totalItems" == 45
jsonpath "$.totalPages" == 3
jsonpath "$.items" count == 20
jsonpath "$.items[0].id" == "01a11a8a-7258-7151-b563-333dff378368"
jsonpath "$.items[0].isCompleted" == true
jsonpath "$.items[0].updatedAt" == "2026-10-09T10:04:03.288Z"
jsonpath "$.items[4].id" == "01a11484-b0b4-7411-be35-b103396a139f"
jsonpath "$.items[4].createdAt" == "2026-10-07T04:00:02.740Z"


# Last page is partial. The oldest item has created_at with zero milliseconds: ".000Z".
GET {{base_url}}/api/v1/todos?page=3
HTTP 200
[Asserts]
jsonpath "$.page" == 3
jsonpath "$.items" count == 5
jsonpath "$.items[0].id" == "01a0fc7f-f9a4-72e4-85b3-ee985210fe90"
jsonpath "$.items[1].id" == "01a0fafe-893b-702b-aab5-d4f75820c5ff"
jsonpath "$.items[3].id" == "01a0f7fb-a869-778e-8eb5-01d697e1f396"
jsonpath "$.items[3].description" == null
jsonpath "$.items[3].dueDate" == null
jsonpath "$.items[4].id" == "01a0f67a-3800-7287-b4be-8dc448864fa5"
jsonpath "$.items[4].createdAt" == "2026-10-01T08:00:00.000Z"
jsonpath "$.items[4].updatedAt" == "2026-10-02T10:00:00.000Z"


# A page past the end is not an error: empty items, same totals.
GET {{base_url}}/api/v1/todos?page=4
HTTP 200
[Asserts]
jsonpath "$.page" == 4
jsonpath "$.pageSize" == 20
jsonpath "$.totalItems" == 45
jsonpath "$.totalPages" == 3
jsonpath "$.items" isEmpty


# Maximum page size returns everything on one page.
GET {{base_url}}/api/v1/todos?pageSize=100
HTTP 200
[Asserts]
jsonpath "$.pageSize" == 100
jsonpath "$.totalPages" == 1
jsonpath "$.items" count == 45


# totalPages rounds up: ceil(45 / 7) = 7.
GET {{base_url}}/api/v1/todos?page=7&pageSize=7
HTTP 200
[Asserts]
jsonpath "$.page" == 7
jsonpath "$.pageSize" == 7
jsonpath "$.totalPages" == 7
jsonpath "$.items" count == 3


# Order ties back to the seed: the very last item is the oldest.
GET {{base_url}}/api/v1/todos?page=45&pageSize=1
HTTP 200
[Asserts]
jsonpath "$.items" count == 1
jsonpath "$.items[0].id" == "01a0f67a-3800-7287-b4be-8dc448864fa5"


# Unknown query parameters are ignored.
GET {{base_url}}/api/v1/todos?sort=title&filter=x
HTTP 200
[Asserts]
jsonpath "$.page" == 1
jsonpath "$.items" count == 20
