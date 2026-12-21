FROM golang:1.27-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS builder
WORKDIR /src
ARG VERSION=dev
ARG COMMIT=none
ARG DATE=unknown

COPY go.mod ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w \
  -X github.com/hellqvio/hec2logstashhttp/internal/version.Version=${VERSION} \
  -X github.com/hellqvio/hec2logstashhttp/internal/version.Commit=${COMMIT} \
  -X github.com/hellqvio/hec2logstashhttp/internal/version.Date=${DATE}" \
  -o /out/hec2logstashhttp ./cmd/hec2logstashhttp

FROM gcr.io/distroless/static-debian12:nonroot@sha256:afa5c872c891853ca7fcf1f12c3edb23f7eeef36189728842dd51042ff57f7ab
WORKDIR /app
COPY --from=builder /out/hec2logstashhttp /app/hec2logstashhttp

EXPOSE 8088
ENTRYPOINT ["/app/hec2logstashhttp"]
