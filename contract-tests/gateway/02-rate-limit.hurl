# Gateway only: rate limiting (60 requests/minute per consumer). Runs LAST: it uses up the
# current minute's allowance, so for up to a minute afterwards the gateway answers 429.
#
# The limit is a fixed one-minute window. The test reads how many requests are left, spends
# exactly that many, and expects the next one to be refused. If the minute rolls over in the
# middle (a fraction of a second of exposure), the last request can succeed: just re-run.

GET {{base_url}}/api/v1/todos?pageSize=1
X-API-Key: {{api_key}}
HTTP 200
[Captures]
remaining: header "X-RateLimit-Remaining-Minute" toInt
[Asserts]
header "X-RateLimit-Limit-Minute" == "60"
header "RateLimit-Limit" exists
header "RateLimit-Remaining" exists


# Spend what is left of this minute.
GET {{base_url}}/api/v1/todos?pageSize=1
X-API-Key: {{api_key}}
[Options]
repeat: {{remaining}}
HTTP 200


# Over the limit: 429 Problem Details from the gateway, with Retry-After.
GET {{base_url}}/api/v1/todos?pageSize=1
X-API-Key: {{api_key}}
HTTP 429
[Asserts]
header "Content-Type" == "application/problem+json"
header "Retry-After" exists
header "X-Backend" not exists
jsonpath "$.type" == "https://todo.example/problems/rate-limited"
jsonpath "$.title" == "Too Many Requests"
jsonpath "$.status" == 429
jsonpath "$.detail" == "The rate limit has been exceeded."
jsonpath "$.instance" == "/api/v1/todos"
jsonpath "$.*" count == 5
