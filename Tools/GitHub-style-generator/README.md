# GitHub Style Generator

This tool generates the GitHub style with official GitHub style package. npm 5 or above is required (to make use of `package-lock.json`). To update the style, bump the name in `Makefile`, and run:

```bash
npm install
npm update primer-markdown
make
```

Commit the regenerated CSS. The app build does not run this tool.
