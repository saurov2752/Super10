# One service that runs the realtime backend AND serves the overlay + scorecard pages.
FROM node:22-alpine
WORKDIR /app

# copy the monorepo (the backend imports the engine by relative path, and serves
# the overlay package's static files)
COPY . .

# install the backend's runtime deps (ws)
RUN cd packages/backend && npm install --omit=dev --no-audit --no-fund

WORKDIR /app/packages/backend
# Render (and most hosts) inject PORT; the server reads process.env.PORT.
CMD ["node", "--experimental-strip-types", "src/server.ts"]
