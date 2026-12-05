# Sunucu imajı: deploy/docker-compose.yml kurar. Ayarlar ortamdan gelir (api/.env, env_file ile).
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY Kalkan.Api/Kalkan.Api.csproj Kalkan.Api/
RUN dotnet restore Kalkan.Api/Kalkan.Api.csproj
COPY Kalkan.Api/ Kalkan.Api/
RUN dotnet publish Kalkan.Api/Kalkan.Api.csproj -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /out .
# Kapsayıcı içinde her arayüzü dinler; dışarıya yalnızca compose'un yayınladığı port açılır.
ENV ASPNETCORE_URLS=http://0.0.0.0:5080 \
    KALKAN_DB=/data/kalkan.db
EXPOSE 5080
ENTRYPOINT ["dotnet", "Kalkan.Api.dll"]
