# Swagger UI with the API contract and the demo API key filled in (swagger-initializer.js).
# Used by compose.prod.yaml (pushed as todo-api-swagger-ui) and by compose.yaml, which also mounts
# openapi.yaml over the copy below so contract edits show up without a rebuild.
FROM swaggerapi/swagger-ui:v5.36.0
COPY swagger-initializer.js /usr/share/nginx/html/swagger-initializer.js
COPY openapi.yaml /usr/share/nginx/html/contract/openapi.yaml
