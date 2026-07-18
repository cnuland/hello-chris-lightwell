#!/bin/bash
set -euo pipefail

: "${JF_PRODUCT_HOME:=/opt/jfrog/artifactory}"

# When an empty volume is mounted over var/, seed it from the pristine copy
# baked into the image so Artifactory finds its expected directory skeleton.
if [ -z "$(ls -A "${JF_PRODUCT_HOME}/var" 2>/dev/null)" ]; then
    echo "entrypoint: seeding empty ${JF_PRODUCT_HOME}/var from image"
    cp -r "${JF_PRODUCT_HOME}/var.seed/." "${JF_PRODUCT_HOME}/var/"
fi

exec "${JF_PRODUCT_HOME}/app/bin/artifactory.sh"
