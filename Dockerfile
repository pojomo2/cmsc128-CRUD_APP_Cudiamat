FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src

COPY . .
RUN dotnet publish TodoApp/TodoApp.csproj \
    -c Release \
    -o /out \
    --self-contained false

FROM mcr.microsoft.com/dotnet/runtime:10.0
RUN apt-get update && apt-get install -y --no-install-recommends \
    xvfb x11vnc novnc websockify fluxbox \
    libgtk-3-0 libice6 libsm6 libfontconfig1 \
    fonts-dejavu-core ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=build /out /app
COPY start.sh /start.sh
RUN chmod +x /start.sh

ENV DISPLAY=:99
ENV HOME=/data
ENV XDG_CONFIG_HOME=/data/.config

VOLUME /data
EXPOSE 6080

CMD ["/start.sh"]