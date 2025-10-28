FROM python:3.13-alpine AS python-base

# Install build dependencies and Go
# RUN apk add --no-cache \
#     wget \
#     tar \
#     gcc \
#     musl-dev \
#     linux-headers \
#     git

# Install Go 1.24
# RUN wget https://go.dev/dl/go1.25.3.linux-amd64.tar.gz && \
#     tar -C /usr/local -xzf go1.25.3.linux-amd64.tar.gz && \
#     rm go1.24.0.linux-amd64.tar.gz

ENV PATH="/usr/local/go/bin:${PATH}"

# Set up Python application
WORKDIR /code

# Copy requirements and install with pip
# COPY ./containers/security-scanner/requirements.txt /code/requirements.txt
COPY requirements.txt /code/requirements.txt
RUN pip install --no-cache-dir --upgrade -r /code/requirements.txt
COPY ./app /code/app

COPY executables /usr/local/go/bin
RUN nuclei -update-templates

# Create non-root user
RUN addgroup -g 1000 appuser && \
    adduser -D -u 1000 -G appuser appuser && \
    chown -R appuser:appuser /code

# Switch to non-root user
USER appuser

EXPOSE 8082

CMD ["fastapi", "run", "app/main.py", "--port", "8082"]
