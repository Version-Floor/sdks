# Workflows

`ci.yml`, `smoke.yml` and `codeql.yml` run in the public mirror and call the composite actions in `../actions`. The monorepo calls the same actions from `.github/workflows/sdk-ci.yml`. The publish and release workflows are tag driven.
