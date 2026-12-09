FROM python:3.11-slim

# Debian security updates. The upstream base tag ships packages behind
# Debian's security archive, and `docker build --pull` does NOT close that --
# it only refreshes a tag that is itself stale. This fixes the image at BUILD
# time, so it is only as fresh as the last rebuild.
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*

# The python image's own build tooling is separately stale: `wheel` and
# setuptools' vendored `jaraco.context` each carry a HIGH with a published
# fix. Build-time tools rather than runtime imports, but free to update.
RUN pip install --no-cache-dir --upgrade pip setuptools wheel
WORKDIR /app
COPY requirements.txt .

# CACHE BUSTER -- do not remove.
#
# requirements.txt floors the SDK rather than pinning it, which is meant to
# float. But the file never changes, so Docker reuses this layer forever and
# pip never runs again: the floor creates the ILLUSION of floating while the
# layer cache freezes whatever version was current on the day of the last
# source edit.
#
# `--no-cache-dir` below does NOT help: that is pip's download cache, not
# Docker's layer cache.
#
# ADD of a remote URL is re-fetched and compared on every build, so this
# layer -- and the pip install under it -- invalidates exactly when something
# is published to that project, and not otherwise. No build arg to remember,
# no --no-cache: a plain `docker compose build` is enough.
#
# It does mean the build needs PyPI reachable. So does the pip install on the
# next line, so this adds no failure mode that was not already there.
ADD https://pypi.org/pypi/signalwire-sdk/json /tmp/sdk-release.json
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
# 5000 matches what Dokku proxies to, so the port the app reads and the port
# the proxy targets cannot disagree. Locally, PORT can still be overridden.
#
# No EXPOSE on purpose: Dokku maps an exposed port to the same port on the
# host, so nginx would serve the app on 5000 instead of 80. Without it Dokku
# uses its default, port 80 to 5000. `docker run -p` works without it.
ENV PORT=5000
# Single worker on purpose: per-call order state in state.py is in-process,
# so a second worker would serve calls that cannot see the order.
CMD ["python", "app.py"]
