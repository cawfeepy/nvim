return {
  cmd = {'css-variables-language-server', '--stdio'},
  filetypes = {
    'scss',
    'css'
  },
  settings = {
    cssVariables = {
      -- List of files to look for variables in
      lookupFiles = {
        "**/*.css",
        "**/*.scss",
      },
      -- If you want to exclude certain directories like node_modules
      blacklistFolders = {
        "**/.git/**",
        "**/node_modules/**",
        "**/dist/**",
      },
    },
  },
}
