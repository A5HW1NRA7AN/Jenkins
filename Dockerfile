FROM jenkins/jenkins:2.580.3-jdk21

# Run as root to install Docker CLI, AWS CLI, and Maven
USER root

# Install dependencies, Docker CLI, AWS CLI, and Maven.
# jq: required by the OAS auth pipeline's realm-configuration stage, which runs the
# app repo's setup-realm.sh (a jq-heavy Keycloak Admin API script) on this agent.
RUN apt-get update && apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    gnupg \
    jq \
    lsb-release \
    unzip \
    openssh-client \
    maven \
    python3 \
    && mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null \
    && apt-get update \
    && apt-get install -y docker-ce-cli docker-buildx-plugin \
    && curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip" \
    && unzip awscliv2.zip \
    && ./aws/install \
    && rm -rf awscliv2.zip aws \
    && curl -LO "https://dl.k8s.io/release/v1.29.2/bin/linux/amd64/kubectl" \
    && chmod +x kubectl \
    && mv kubectl /usr/local/bin/ \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Telephony EKS clients. The earlier kubectl stays available for shared jobs.
ARG TELEPHONY_KUBECTL_VERSION=v1.36.3
ARG TELEPHONY_HELM_VERSION=v4.2.2
RUN set -eu; \
    temp_dir="$(mktemp -d)"; \
    cd "$temp_dir"; \
    curl -fsSLO "https://dl.k8s.io/release/${TELEPHONY_KUBECTL_VERSION}/bin/linux/amd64/kubectl"; \
    curl -fsSLO "https://dl.k8s.io/release/${TELEPHONY_KUBECTL_VERSION}/bin/linux/amd64/kubectl.sha256"; \
    printf '%s  %s\n' "$(cat kubectl.sha256)" kubectl | sha256sum -c -; \
    install -m 0755 kubectl /usr/local/bin/kubectl-telephony; \
    helm_archive="helm-${TELEPHONY_HELM_VERSION}-linux-amd64.tar.gz"; \
    curl -fsSLO "https://get.helm.sh/${helm_archive}"; \
    curl -fsSLO "https://get.helm.sh/${helm_archive}.sha256sum"; \
    printf '%s  %s\n' "$(awk '{print $1}' "${helm_archive}.sha256sum")" "$helm_archive" | sha256sum -c -; \
    tar -xzf "$helm_archive"; \
    install -m 0755 linux-amd64/helm /usr/local/bin/helm; \
    rm -rf "$temp_dir"

# Switch back to jenkins user
USER jenkins

# Skip initial setup wizard
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"

# Copy plugins definition
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt

# Run jenkins-plugin-cli to pre-install plugins during docker build
RUN jenkins-plugin-cli -f /usr/share/jenkins/ref/plugins.txt
