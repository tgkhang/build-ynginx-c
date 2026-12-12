# Release image of ynginx, run side by side with real nginx by docker-compose.yml.
FROM debian:trixie-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends gcc libc6-dev make
WORKDIR /src
COPY Makefile ./
COPY src ./src
RUN make release

FROM debian:trixie-slim
COPY --from=build /src/build/release/ynginx /usr/local/bin/ynginx
EXPOSE 8080
CMD ["ynginx", "-c", "/etc/ynginx/ynginx.conf"]
