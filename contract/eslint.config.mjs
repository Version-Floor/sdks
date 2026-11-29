import { createConfig } from '@versiongate/tooling/eslint';

export default [{ ignores: ['fixtures/**'] }, ...createConfig(import.meta.dirname)];
