ARG BASE_IMAGE=docker.io/library/debian:13
FROM ${BASE_IMAGE}
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
USER 10001:10001
EXPOSE 8080
STOPSIGNAL SIGINT
CMD ["python3", "-B", "-m", "http.server", "8080", "--directory", "/srv/site"]
