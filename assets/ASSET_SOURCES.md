# HelloDev assets

## Runtime assets

- `fonts/`: Lato Regular (400), Medium (500), Bold (700), and Black (900), bundled locally so typography is consistent offline on Android, iOS, and Web.
- `icons/hellodev-mark.webp`: HelloDev's original compact brand mark.
- `icons/code.webp`: Tabler code icon, used in the post composer and source-code link treatment.
- `icons/github.webp`: Tabler GitHub brand icon, used in the developer profile link row.
- `images/community-illustration.webp`: original HelloDev community illustration used in the responsive feed header.

- `icons/platforms/*.svg`: coding-platform brand marks sourced from the Simple Icons SVG repository at commit `8bfa5320cbdd23ae5160ec5bb74e8464d1f48480`, with upstream metadata linking to provider sources: [LeetCode](https://leetcode.com/store), [Codeforces](https://codeforces.com), [CodeChef](https://www.codechef.com), [GeeksforGeeks](https://www.geeksforgeeks.org), [Stack Overflow](https://stackoverflow.design/brand/logo/) and [HackerRank](https://www.hackerrank.com/about-us/). The SVGs are bundled locally and rendered offline.

## Attribution and licences

- Lato is distributed under the SIL Open Font License 1.1. The full licence is included at [licenses/OFL-Lato.txt](licenses/OFL-Lato.txt). Source: https://github.com/google/fonts/tree/main/ofl/lato
- The Code, GitHub and Rocket outline source icons are from Tabler Icons and are distributed under the MIT licence. The licence is included at [licenses/MIT-Tabler.txt](licenses/MIT-Tabler.txt). Source: https://github.com/tabler/tabler-icons
- The HelloDev brand mark and community illustration were created for this project.
- Simple Icons' library is published under CC0, but its disclaimer makes clear that this does not automatically license every included brand icon or waive provider trademark rights. Review provider-specific usage terms before redistribution or promotional use: https://github.com/simple-icons/simple-icons/blob/develop/DISCLAIMER.md

Tabler icon source files are retained in `source/icons/` and their runtime copies are WebP. Coding-platform marks remain SVG and are rendered locally with `flutter_svg`; no logo is fetched over the network at runtime.
