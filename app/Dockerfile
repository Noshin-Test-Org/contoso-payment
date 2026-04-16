FROM golang:1.25-alpine AS builder
RUN apk --no-cache add ca-certificates
WORKDIR /src
COPY go.mod ./
COPY go.sum ./
RUN go mod download
COPY . ./
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags "-s -w" -o /out/contoso-payment-app main.go

FROM scratch
ENV PORT=8080
WORKDIR /
COPY --from=builder /out/contoso-payment-app /contoso-payment-app
COPY --from=builder /etc/ssl/certs/ /etc/ssl/certs/
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/contoso-payment-app"]
