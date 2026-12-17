FROM public.ecr.aws/lambda/python:3.12

WORKDIR ${LAMBDA_TASK_ROOT}

COPY requirements.txt .
RUN dnf -y upgrade --releasever=latest && dnf clean all \
    && pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir -r requirements.txt \
    && (pip uninstall -y setuptools pip || true) \
    && rm -rf /var/lang/lib/python3.12/ensurepip /var/lang/lib/python3.12/test \
    && python3 -c "import pathlib, shutil; [shutil.rmtree(p, ignore_errors=True) if p.is_dir() else p.unlink(missing_ok=True) for r in ('/var/lang', '/var/runtime', '/usr', '/opt') if pathlib.Path(r).exists() for p in pathlib.Path(r).rglob('*setuptools*')]"

COPY handler.py .

# Run as non-root UID for container hardening
USER 10001:10001

CMD ["handler.handler"]
