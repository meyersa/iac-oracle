# Release builds supply the approved iac-bootc repository@sha256 digest.
ARG BOOTC_BASE
FROM ${BOOTC_BASE} AS runtime

COPY rootfs/ /
COPY quadlets/ /usr/share/containers/systemd/
COPY config/ /usr/share/iac-oracle/config/

RUN firewall-offline-cmd --set-default-zone=iac-oracle \
    && firewall-offline-cmd --check-config \
    && systemctl enable oracle-workloads.target \
    && bootc container lint
