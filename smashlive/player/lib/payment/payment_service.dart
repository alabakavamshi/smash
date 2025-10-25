import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class PaymentService {
  static final String _secretKey = dotenv.get('STRIPE_SECRET_KEY');
  static final String _publishableKey = dotenv.get('STRIPE_PUBLISHABLE_KEY');
  
  static String get publishableKey => _publishableKey;

  static Future<Map<String, dynamic>?> createPaymentIntent({
    required double amount,
    required String currency,
    required String tournamentName,
    required String userId,
    required String tournamentId,
    required String eventName,
  }) async {
    try {
      final url = Uri.parse('https://api.stripe.com/v1/payment_intents');
      
      final response = await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $_secretKey',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: {
          'amount': (amount * 100).toStringAsFixed(0), // Convert to cents
          'currency': currency.toLowerCase(),
          'metadata[userId]': userId,
          'metadata[tournamentId]': tournamentId,
          'metadata[tournamentName]': tournamentName,
          'metadata[eventName]': eventName,
          'automatic_payment_methods[enabled]': 'true',
        },
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        print('Stripe API Error: ${response.statusCode} - ${response.body}');
        return null;
      }
    } catch (e) {
      print('Payment intent creation error: $e');
      return null;
    }
  }

  static Future<bool> confirmPayment(String paymentIntentId) async {
    try {
      final url = Uri.parse('https://api.stripe.com/v1/payment_intents/$paymentIntentId');
      
      final response = await http.get(
        url,
        headers: {
          'Authorization': 'Bearer $_secretKey',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['status'] == 'succeeded';
      }
      return false;
    } catch (e) {
      print('Payment confirmation error: $e');
      return false;
    }
  }
}