ARG BASE_IMAGE=docker.io/library/debian:13
FROM ${BASE_IMAGE} AS builder
RUN apt-get update && apt-get install -y --no-install-recommends golang-go ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY main.go .
RUN CGO_ENABLED=0 go build -trimpath -o /training-go main.go

FROM ${BASE_IMAGE}
COPY --from=builder /training-go /usr/local/bin/training-go
USER 10001:10001
EXPOSE 8080
CMD ["/usr/local/bin/training-go"]
