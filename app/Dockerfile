FROM golang:1.23-alpine AS builder
WORKDIR /src
COPY app/go.mod ./
COPY app/go.sum ./
RUN go mod download
COPY app/ ./
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags "-s -w" -o /out/rca-e2e-app main.go

FROM scratch
ENV PORT=8080
WORKDIR /
COPY --from=builder /out/rca-e2e-app /rca-e2e-app
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/rca-e2e-app"]
