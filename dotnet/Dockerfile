# syntax=docker/dockerfile:1

# --- build -------------------------------------------------------------------
# Runs on the build host's architecture: the framework-dependent publish output is portable IL,
# so one build serves every target platform (no emulation).
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:11.0 AS build
WORKDIR /src

# Restore first, from project files only, so the package layer is cached across code changes.
COPY Directory.Build.props ./
COPY src/Todo.Domain/Todo.Domain.csproj src/Todo.Domain/
COPY src/Todo.Application/Todo.Application.csproj src/Todo.Application/
COPY src/Todo.Infrastructure/Todo.Infrastructure.csproj src/Todo.Infrastructure/
COPY src/Todo.Api/Todo.Api.csproj src/Todo.Api/
RUN dotnet restore src/Todo.Api/Todo.Api.csproj

COPY src/ src/
RUN dotnet publish src/Todo.Api/Todo.Api.csproj -c Release -o /app --no-restore

# --- runtime -----------------------------------------------------------------
FROM mcr.microsoft.com/dotnet/aspnet:11.0-alpine AS runtime
WORKDIR /app
COPY --from=build /app ./

ENV PORT=8080
EXPOSE 8080
# Non-root user provided by the official .NET images.
USER $APP_UID
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=10 \
    CMD wget -qO- http://127.0.0.1:8080/health >/dev/null || exit 1
ENTRYPOINT ["dotnet", "Todo.Api.dll"]
