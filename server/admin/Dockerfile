FROM golang:1.22-alpine AS build
WORKDIR /src
COPY backend/ ./
RUN go mod init xlcloud/admin 2>/dev/null; \
    go get github.com/gin-gonic/gin@v1.10.0 github.com/go-sql-driver/mysql@v1.8.1; \
    go mod tidy && CGO_ENABLED=0 go build -ldflags="-s -w" -o /admin .

FROM alpine:3.20
RUN apk add --no-cache ca-certificates
WORKDIR /app
COPY --from=build /admin /app/admin
COPY web/ /app/web/
EXPOSE 8090
ENTRYPOINT ["/app/admin"]
