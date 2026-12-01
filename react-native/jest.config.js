module.exports = {
  preset: 'react-native',
  testMatch: ['<rootDir>/test/**/*.test.ts'],
  modulePathIgnorePatterns: ['<rootDir>/lib/'],
  // Lets Jest transform React Native sources under pnpm's .pnpm store layout.
  transformIgnorePatterns: [
    'node_modules/(?!(\\.pnpm|(jest-)?react-native|@react-native(-community)?))',
  ],
};
