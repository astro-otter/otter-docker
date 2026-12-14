# syntax=docker/dockerfile:1
FROM ubuntu:22.04
EXPOSE 8080
EXPOSE 8529

# move into the home directory
RUN mkdir /home/default-user/
RUN mkdir /home/default-user/astro-otter
RUN mkdir /home/default-user/otterdb
RUN mkdir /home/otteruser/

# copy over the otter, otterdb, and examples
ADD otter /home/default-user/astro-otter

# install dependences
# Install dependencies and the GPG key
RUN apt-get update && apt-get install -y \
    python3 \
    python3-pip \
    git \
    pkg-config

RUN pip install --upgrade pip
RUN pip install --upgrade setuptools setuptools_scm wheel pyArango

### Install API
# working directory for installs
WORKDIR /home/default-user/astro-otter/
RUN pip install --no-cache-dir $(pwd)[standard]

# fix some permissions issues
RUN echo '{"data_dir": "/home/otteruser/"}' > /home/otteruser/.dustmapsrc

### Start the website server
WORKDIR /home/default-user/
#RUN git clone https://github.com/astro-otter/otter-web.git
#WORKDIR /home/default-user/otter-web
#RUN pip install --no-cache-dir $(pwd)
# --- CPU-only heavy frameworks FIRST, so the app install finds them satisfied ---
# CPU-only PyTorch: drops the nvidia-* CUDA wheels (2.7 GB) and triton (691 MB)
RUN pip install --no-cache-dir \
        --index-url https://download.pytorch.org/whl/cpu \
        torch
# CPU-only TensorFlow: ~1.9 GB -> ~600 MB
RUN pip install --no-cache-dir tensorflow-cpu

# --- Now the application ---
RUN git clone --depth 1 https://github.com/astro-otter/otter-web.git
WORKDIR /home/default-user/otter-web
RUN pip install --no-cache-dir $(pwd)

# deal with user stuff
RUN groupadd -g 1001 otteruser && \
    useradd -u 1001 -g otteruser -s /bin/sh -m otteruser
RUN chown -R otteruser:otteruser /home/
USER otteruser

# when started run:
CMD python3 start.py