import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders a bundled provider brand mark. Platform initials are never used as
/// a fallback; an unknown provider leaves the logo slot empty instead.
class CodingPlatformLogo extends StatelessWidget {
  const CodingPlatformLogo({
    required this.platform,
    this.size = 24,
    super.key,
  });

  final String platform;
  final double size;

  static const _assets = <String, String>{
    'leetcode': 'assets/icons/platforms/leetcode.svg',
    'codeforces': 'assets/icons/platforms/codeforces.svg',
    'codechef': 'assets/icons/platforms/codechef.svg',
    'geeksforgeeks': 'assets/icons/platforms/geeksforgeeks.svg',
    'gfg': 'assets/icons/platforms/geeksforgeeks.svg',
    'stackoverflow': 'assets/icons/platforms/stackoverflow.svg',
    'hackerrank': 'assets/icons/platforms/hackerrank.svg',
  };

  static const _colors = <String, Color>{
    'leetcode': Color(0xFFFFA116),
    'codeforces': Color(0xFF1F8ACB),
    'codechef': Color(0xFF5B4638),
    'geeksforgeeks': Color(0xFF2F8D46),
    'gfg': Color(0xFF2F8D46),
    'stackoverflow': Color(0xFFF58025),
    'hackerrank': Color(0xFF00EA64),
  };

  static const _labels = <String, String>{
    'leetcode': 'LeetCode logo',
    'codeforces': 'Codeforces logo',
    'codechef': 'CodeChef logo',
    'geeksforgeeks': 'GeeksforGeeks logo',
    'gfg': 'GeeksforGeeks logo',
    'stackoverflow': 'Stack Overflow logo',
    'hackerrank': 'HackerRank logo',
  };

  @override
  Widget build(BuildContext context) {
    final asset = _assets[platform.toLowerCase()];
    if (asset == null) return SizedBox.square(dimension: size);

    final color = _colors[platform.toLowerCase()];
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticsLabel: _labels[platform.toLowerCase()],
      colorFilter: color == null
          ? null
          : ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
