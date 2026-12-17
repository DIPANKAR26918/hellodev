# HelloDev assets

## Runtime assets

- `fonts/`: Lato Regular (400), Medium (500), Bold (700), and Black (900), bundled locally so typography is consistent offline on Android, iOS, and Web.
- `icons/hellodev-mark.webp`: HelloDev's original compact brand mark.
- `icons/code.webp`: Tabler code icon, used in the post composer and source-code link treatment.
- `icons/github.webp`: Tabler GitHub brand icon, used in the developer profile link row.
- `images/community-illustration.webp`: original HelloDev community illustration used in the responsive feed header.

## Attribution and licences

- Lato is distributed under the SIL Open Font License 1.1. The full licence is included at [licenses/OFL-Lato.txt](licenses/OFL-Lato.txt). Source: https://github.com/google/fonts/tree/main/ofl/lato
- The Code, GitHub and Rocket outline source icons are from Tabler Icons and are distributed under the MIT licence. The licence is included at [licenses/MIT-Tabler.txt](licenses/MIT-Tabler.txt). Source: https://github.com/tabler/tabler-icons
- The HelloDev brand mark and community illustration were created for this project.

SVG source files for the Tabler icons are retained in `source/icons/`. Flutter renders the optimized WebP runtime copies directly, so no extra SVG runtime dependency is required.
