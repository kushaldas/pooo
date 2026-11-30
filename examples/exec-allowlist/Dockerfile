ARG APP_IMAGE=localhost/training-web:lab
FROM ${APP_IMAGE}
USER 0
ARG EXEC_PROFILE
COPY restrict-exec.sh /root/restrict-exec.sh
RUN /bin/sh /root/restrict-exec.sh "$EXEC_PROFILE"
ENV LESSSECURE=1
USER 10001:10001
