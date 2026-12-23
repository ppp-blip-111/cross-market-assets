import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'pages/home_page.dart';
import 'providers/portfolio_provider.dart';
import 'utils/formatters.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CrossMarketAssetsApp());
}

class CrossMarketAssetsApp extends StatelessWidget {
  const CrossMarketAssetsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => PortfolioProvider()..initialize(),
      child: MaterialApp(
        title: '跨市场资产统计',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            surface: AppColors.background,
          ),
          scaffoldBackgroundColor: AppColors.background,
          appBarTheme: const AppBarTheme(
            foregroundColor: AppColors.textPrimary,
            centerTitle: false,
          ),
        ),
        home: const HomePage(),
      ),
    );
  }
}
