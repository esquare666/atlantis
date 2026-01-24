FROM ghcr.io/runatlantis/atlantis:v0.37.1

ENV LOCAL_BIN=/usr/local/bin
ENV ATLANTIS_HOME=/home/atlantis
ENV ATLANTIS_DEFAULT_TF_VERSION="v1.13.3"
ARG TERRAGRUNT_VERSION="v0.93.12"
ARG TERRAGRUNT_ATLANTIS_CONFIG_VERSION="1.20.0"


# Switch to root
USER root

# Install basic packages
RUN apk --update --no-cache add ca-certificates openssl openssh-client curl git jq python3 py3-pip make g++ github-cli

# Install Terragrunt
ADD https://github.com/gruntwork-io/terragrunt/releases/download/${TERRAGRUNT_VERSION}/terragrunt_linux_amd64 $LOCAL_BIN/terragrunt
RUN chmod +x $LOCAL_BIN/terragrunt

# Install terragrunt-atlantis-config
RUN wget https://github.com/transcend-io/terragrunt-atlantis-config/releases/download/v${TERRAGRUNT_ATLANTIS_CONFIG_VERSION}/terragrunt-atlantis-config_${TERRAGRUNT_ATLANTIS_CONFIG_VERSION}_linux_amd64 && \
    mv terragrunt-atlantis-config_${TERRAGRUNT_ATLANTIS_CONFIG_VERSION}_linux_amd64 terragrunt-atlantis-config && \
    chmod +x terragrunt-atlantis-config && \
    mv terragrunt-atlantis-config $LOCAL_BIN

# Add atlantis config
ADD repos.yaml ${ATLANTIS_HOME}/repos.yaml
# Create script to decrypt secrets when started
ADD bootstrap.sh ${ATLANTIS_HOME}/bootstrap.sh
RUN chmod +x ${ATLANTIS_HOME}/bootstrap.sh

# ENV ATLANTIS_GH_APP_KEY_FILE=/home/atlantis/data/gh-app-key-file.pem
# Global plugin cache
ENV TF_PLUGIN_CACHE_DIR="/home/atlantis/data/.terraform.d/plugin-cache"
RUN mkdir -p ${TF_PLUGIN_CACHE_DIR}
ENV TF_IN_AUTOMATION=1
# https://developer.hashicorp.com/terraform/cli/config/config-file#allowing-the-provider-plugin-cache-to-break-the-dependency-lock-file
ENV TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=1

COPY policy/ ${ATLANTIS_HOME}/policy/
RUN find ${ATLANTIS_HOME}/policy/ -name "*.sh" -exec chmod +x {} \;

# Transfer ownership back to atlantis
RUN chown -R atlantis:atlantis /home/atlantis
USER atlantis

# Image startup
ENTRYPOINT ["/home/atlantis/bootstrap.sh"]
CMD ["/usr/local/bin/docker-entrypoint.sh", "server"]
