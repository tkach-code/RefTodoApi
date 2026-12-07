# Production gateway image: Kong with this repo's declarative config baked in.
# Development mounts kong.yml instead (compose.yaml); keep the version in step with it.
FROM kong:3.9.5
COPY kong.yml /kong/kong.yml
