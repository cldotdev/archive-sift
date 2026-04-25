# syntax=docker/dockerfile:1.7
# Base image: Alpine 3.21 (pinned by digest; update via docker buildx imagetools inspect alpine:3.21)
FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d

RUN apk add --no-cache \
        bash=5.2.37-r0 \
        7zip=24.08-r0 \
        zip=3.0-r13 \
        coreutils=9.5-r2 \
        file=5.46-r2 \
        tini=0.19.0-r3 \
 && addgroup -g 1000 scanner \
 && adduser -D -u 1000 -G scanner scanner

COPY --chmod=0755 scripts/sift.sh /usr/local/bin/archive-sift

USER scanner
WORKDIR /data

ENTRYPOINT ["/sbin/tini", "--", "/usr/local/bin/archive-sift"]
