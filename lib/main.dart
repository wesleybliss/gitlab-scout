import 'package:flutter/material.dart';
import 'package:myapp/screens/pipelines/pipelines.dart';
import 'package:myapp/services/notification_service.dart';

void main() async {
  // Ensure that the Flutter binding is initialized before using platform channels.
  WidgetsFlutterBinding.ensureInitialized();

  // Run the application.
  runApp(const MyApp());
  await NotificationService.initNotifications();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GitLab Scout',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: Colors.blueGrey,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        colorScheme: ColorScheme.fromSwatch(
          primarySwatch: Colors.blueGrey,
        ).copyWith(secondary: Colors.tealAccent),
      ),
      home: const PipelinesScreen(),
    );
  }
}
