# Build wheel inputs before building with the repository root context.
FROM ghcr.io/docling-project/docling-serve-cpu:v1.42.0@sha256:a933b32a8a7560547e0f31c06083009fcb99839f793c0b7c96e25cdad38e5b27 AS cleaned
ARG TARGETARCH
USER 0
# The EL10 Python RPMs already include the CVE-2026-115557 fix. The old
# upstream seed is not needed. Keep the RPM-managed, debundled ensurepip seed.
RUN rm /src/root/opt/wheels/pip-24.2-py3-none-any.whl
COPY --chown=1001:0 integrations/stackgen_serve/wheels/pip-26.2.2-py3-none-any.whl /tmp/python-wheels/
COPY --chown=1001:0 integrations/stackgen_serve/pillow-wheels/${TARGETARCH}/ /tmp/pillow-wheels/
COPY --chown=1001:0 integrations/stackgen_serve/dist/*.whl /tmp/fork-wheels/
USER 1001
# Use our tested, rebuilt Pillow wheel without resolving any wheel dependencies.
RUN echo 'fd7f4dfa8190e014013b9f08f3e973f4e4c26ffd179a204895533a7254813a70  /tmp/python-wheels/pip-26.2.2-py3-none-any.whl' | sha256sum -c - \
    && (cd /tmp/pillow-wheels && sha256sum -c SHA256SUMS) \
    && python -c "from importlib.metadata import distributions; assert 'docling' not in {d.metadata['Name'] for d in distributions()}" \
    && python -m pip install --no-index --no-deps --force-reinstall /tmp/python-wheels/*.whl \
    && python -m pip install --no-index --no-deps --force-reinstall /tmp/pillow-wheels/*.whl /tmp/fork-wheels/*.whl \
    && rm -rf /tmp/python-wheels /tmp/pillow-wheels /tmp/fork-wheels \
    && sources=$(find /opt/app-root -xdev -path '*/transformers/testing_utils.py' -print -delete) \
    && bytecode=$(find /opt/app-root -xdev -path '*/transformers/__pycache__/testing_utils*.pyc' -print -delete) \
    && test -n "$sources" \
    && test -n "$bytecode"

# Xray reads every layer. Publish only the cleaned filesystem and recreate the
# upstream runtime config recorded in base-runtime.json.
FROM scratch
COPY --from=cleaned / /
ENV PYTHON_VERSION=3.14 \
    PYTHONUNBUFFERED=1 \
    PYTHONIOENCODING=utf-8 \
    LC_ALL=en_US.UTF-8 \
    LANG=en_US.UTF-8 \
    CNB_STACK_ID=com.redhat.stacks.ubi10-python-314 \
    CNB_USER_ID=1001 \
    CNB_GROUP_ID=0 \
    PIP_NO_CACHE_DIR=off \
    STI_SCRIPTS_PATH=/usr/libexec/s2i \
    APP_ROOT=/opt/app-root \
    HOME=/opt/app-root/src \
    PLATFORM=el10 \
    PATH=/opt/app-root/bin:/opt/app-root/src/bin:/opt/app-root/src/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    BASH_ENV=/opt/app-root/bin/activate \
    ENV=/opt/app-root/bin/activate \
    PROMPT_COMMAND=". /opt/app-root/bin/activate" \
    SUMMARY="Minimal platform for building and running Python 3.14 applications" \
    DESCRIPTION="Python 3.14 available as container is a base platform for building and running various Python 3.14 applications and frameworks. Python is an easy to learn, powerful programming language. It has efficient high-level data structures and a simple but effective approach to object-oriented programming. Python's elegant syntax and dynamic typing, together with its interpreted nature, make it an ideal language for scripting and rapid application development in many areas on most platforms." \
    TESSDATA_PREFIX=/usr/share/tesseract/tessdata/ \
    OMP_NUM_THREADS=4 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/opt/app-root \
    DOCLING_SERVE_ARTIFACTS_PATH=/opt/app-root/src/.cache/docling/models \
    LD_PRELOAD=/usr/local/lib/libmimalloc.so
USER 1001
WORKDIR /opt/app-root/src
EXPOSE 5001 8080
ENTRYPOINT ["/opt/app-root/bin/python", "-m", "stackgen_docling"]
CMD ["run"]
