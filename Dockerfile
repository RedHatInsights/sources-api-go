################################
# STEP 1 build executable binary
################################
FROM registry.access.redhat.com/hi/go:latest-fips-builder@sha256:8226f070f19a5351e7ecf4e2b0af7642a818bd12d77b42c685292620d6fa71dd AS builder

USER 0

WORKDIR /workspace

# Cache deps before copying source so that we do not need to re-download for every build
COPY go.mod go.sum .

# Fetch dependencies hermetically by sourcing the local prefetch cache
RUN if [ -f /cachi2/cachi2.env ]; then . /cachi2/cachi2.env; fi && \
    go mod download

# Now copy the rest of the files for build
COPY . .

# Build the binaries using the local cached modules
RUN if [ -f /cachi2/cachi2.env ]; then . /cachi2/cachi2.env; fi && \
    go build -ldflags "-w -s" -o sources-api-go . && \
    go build -ldflags "-w -s" -o reencrypt ./cmd/reencrypt

############################
# STEP 2 build a small image
############################
FROM registry.access.redhat.com/hi/go:latest-fips@sha256:b0856f40b8b34a5289830bddfa61c9bbbaf29e798086bda45a864ceee380e25d

# The Sources API leaves the RDS CA in a file when the Clowder configuration
# is loaded. In order to avoid permission errors when writing the file to
# the directory, we create one and give it all the permissions.
#
# We have attempted creating a particular user, creating a directory for that
# user and giving it permissions with "chown", but for some reason even
# though things worked locally they did not in stage.
WORKDIR /app
RUN chmod 777 /app

# Copy the binaries and the license. The reencrypt tool ships next to the
# server so it can be run against the deployed environment (e.g. via an
# ephemeral container or kubectl exec with the pod's encryption env) — see
# the encryption migration runbook for its modes.
COPY --from=builder /workspace/sources-api-go /app/sources-api-go
COPY --from=builder /workspace/reencrypt /app/reencrypt
COPY licenses/LICENSE /app/licenses/LICENSE

USER 1001

ENTRYPOINT ["/app/sources-api-go"]
