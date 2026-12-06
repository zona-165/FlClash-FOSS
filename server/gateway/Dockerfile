FROM golang:1.22-alpine AS build
WORKDIR /src
COPY go.mod ./
# go.sum 在首次 `go mod tidy` 后生成, 这里容忍其不存在
COPY . .
RUN go mod tidy && CGO_ENABLED=0 go build -ldflags="-s -w" -o /gateway .

FROM alpine:3.20
RUN apk add --no-cache ca-certificates
COPY --from=build /gateway /gateway
EXPOSE 8080
ENTRYPOINT ["/gateway"]
