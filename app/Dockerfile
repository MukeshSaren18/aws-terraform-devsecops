FROM public.ecr.aws/lambda/python:3.12

WORKDIR ${LAMBDA_TASK_ROOT}

COPY requirements.txt .
RUN dnf -y upgrade --releasever=latest && dnf clean all \
    && pip install --no-cache-dir --upgrade pip "setuptools>=78.1.1" \
    && pip install --no-cache-dir -r requirements.txt

COPY handler.py .

# Run as non-root UID for container hardening
USER 10001:10001

CMD ["handler.handler"]
