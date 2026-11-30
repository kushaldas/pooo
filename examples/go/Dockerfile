ARG BASE_IMAGE=docker.io/library/debian:13
FROM ${BASE_IMAGE}
COPY web /usr/local/bin/training-go
USER 10001:10001
EXPOSE 8080
CMD ["/usr/local/bin/training-go"]
