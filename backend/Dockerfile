FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src

COPY TerraVia.sln ./
COPY src/TerraVia.Domain/TerraVia.Domain.csproj src/TerraVia.Domain/
COPY src/TerraVia.Application/TerraVia.Application.csproj src/TerraVia.Application/
COPY src/TerraVia.Infrastructure/TerraVia.Infrastructure.csproj src/TerraVia.Infrastructure/
COPY src/TerraVia.Api/TerraVia.Api.csproj src/TerraVia.Api/
COPY tests/TerraVia.Domain.Tests/TerraVia.Domain.Tests.csproj tests/TerraVia.Domain.Tests/

RUN dotnet restore TerraVia.sln

COPY . .
RUN dotnet publish src/TerraVia.Api/TerraVia.Api.csproj -c Release -o /app/publish --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app

ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080

COPY --from=build /app/publish .
ENTRYPOINT ["dotnet", "TerraVia.Api.dll"]
