import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart' hide Card;
import 'package:game_app/payment/payment_service.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:toastification/toastification.dart';

class RegistrationPaymentPage extends StatefulWidget {
  final double amount;
  final String tournamentName;
  final String tournamentId;
  final String eventName;
  final String userId;
  final bool canPayAtVenue;
  final VoidCallback onPaymentSuccess;
  final VoidCallback onPaymentSkip;

  const RegistrationPaymentPage({
    super.key,
    required this.amount,
    required this.tournamentName,
    required this.tournamentId,
    required this.eventName,
    required this.userId,
    required this.canPayAtVenue,
    required this.onPaymentSuccess,
    required this.onPaymentSkip,
  });

  @override
  State<RegistrationPaymentPage> createState() => _RegistrationPaymentPageState();
}

class _RegistrationPaymentPageState extends State<RegistrationPaymentPage> {
  final CardFormEditController _cardController = CardFormEditController();
  bool _isProcessing = false;
  bool _payAtVenue = false;

  @override
  void initState() {
    super.initState();
    Stripe.publishableKey = PaymentService.publishableKey;
    Stripe.instance.applySettings();
  }

  Future<void> _handlePayment() async {
    if (_payAtVenue) {
      widget.onPaymentSkip();
      return;
    }

    if (!_cardController.details.complete) {
      _showErrorToast('Payment Error', 'Please enter valid card details');
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      // Create payment intent for registration
      final paymentIntent = await PaymentService.createPaymentIntent(
        amount: widget.amount,
        currency: 'USD',
        tournamentName: widget.tournamentName,
        userId: widget.userId,
        tournamentId: widget.tournamentId,
        eventName: widget.eventName,
      );

      if (paymentIntent == null) {
        throw Exception('Failed to create payment intent');
      }

      // Confirm payment with Stripe
      await Stripe.instance.confirmPayment(
        paymentIntentClientSecret: paymentIntent['client_secret'],
        data: PaymentMethodParams.card(
          paymentMethodData: PaymentMethodData(
            billingDetails: BillingDetails(
              email: 'user@example.com', // You can collect this from user profile
            ),
          ),
        ),
      );

      // Verify payment
      final isSuccess = await PaymentService.confirmPayment(paymentIntent['id']);
      
      if (isSuccess && mounted) {
        _showSuccessToast('Payment Successful', 'Your registration payment has been processed');
        
        // Update user registration with payment status
        await _updateRegistrationWithPayment(paymentIntent['id']);
        
        widget.onPaymentSuccess();
      } else {
        throw Exception('Payment verification failed');
      }
    } on StripeException catch (e) {
      _showErrorToast('Payment Failed', e.error.localizedMessage ?? 'Payment failed');
    } catch (e) {
      _showErrorToast('Payment Error', 'An error occurred during payment: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _updateRegistrationWithPayment(String paymentIntentId) async {
    try {
      // Update the tournament's participants list with payment status
      final tournamentDoc = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId)
          .get();

      if (tournamentDoc.exists) {
        final data = tournamentDoc.data()!;
        final events = data['events'] as List<dynamic>;
        
        // Find and update the specific event
        final updatedEvents = events.map((event) {
          final eventMap = event as Map<String, dynamic>;
          if (eventMap['name'] == widget.eventName) {
            // Add user to participants with payment status
            final participants = List<String>.from(eventMap['participants'] ?? []);
            if (!participants.contains(widget.userId)) {
              participants.add(widget.userId);
            }
            
            return {
              ...eventMap,
              'participants': participants,
            };
          }
          return event;
        }).toList();

        // Update tournament document
        await FirebaseFirestore.instance
            .collection('tournaments')
            .doc(widget.tournamentId)
            .update({
              'events': updatedEvents,
              'lastUpdated': FieldValue.serverTimestamp(),
            });

        // Create a payment record
        await FirebaseFirestore.instance
            .collection('tournament_payments')
            .add({
              'tournamentId': widget.tournamentId,
              'eventName': widget.eventName,
              'userId': widget.userId,
              'amount': widget.amount,
              'paymentIntentId': paymentIntentId,
              'paymentStatus': 'paid',
              'paymentMethod': 'card',
              'paidAt': FieldValue.serverTimestamp(),
              'createdAt': FieldValue.serverTimestamp(),
            });
      }
    } catch (e) {
      print('Error updating registration with payment: $e');
      throw Exception('Failed to update registration');
    }
  }

  void _showSuccessToast(String title, String message) {
    toastification.show(
      context: context,
      type: ToastificationType.success,
      title: Text(title),
      description: Text(message),
      autoCloseDuration: const Duration(seconds: 4),
    );
  }

  void _showErrorToast(String title, String message) {
    toastification.show(
      context: context,
      type: ToastificationType.error,
      title: Text(title),
      description: Text(message),
      autoCloseDuration: const Duration(seconds: 4),
    );
  }

  @override
  void dispose() {
    _cardController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text('Registration Payment', style: GoogleFonts.poppins()),
        backgroundColor: const Color(0xFF6C9A8B),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tournament & Event Info
            Card(
              color: Colors.black,
              child: Padding(
                
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.tournamentName, 
                      style: GoogleFonts.poppins(
                        fontSize: 18, 
                        fontWeight: FontWeight.bold
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Event: ${widget.eventName}',
                      style: GoogleFonts.poppins(fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Registration Fee: \$${widget.amount.toStringAsFixed(2)}',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Pay at Venue Option
            if (widget.canPayAtVenue) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _payAtVenue,
                        onChanged: (value) {
                          setState(() {
                            _payAtVenue = value ?? false;
                          });
                        },
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pay at Venue', 
                              style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Pay your registration fee when you arrive at the tournament venue',
                              style: GoogleFonts.poppins(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],

           
            if (!_payAtVenue) ...[
              Text(
                'Card Details', 
                style: GoogleFonts.poppins(fontWeight: FontWeight.bold,color: Colors.black),
              ),
              const SizedBox(height: 8),
              CardFormField(
                controller: _cardController,
                style: CardFormStyle(
                  backgroundColor: Colors.white,
                  borderWidth: 1,
                  borderColor: Colors.grey.shade300,
                  borderRadius: 8,
                  textColor: Colors.black,
                  placeholderColor: Colors.grey.shade500,
                ),
              ),
              const SizedBox(height: 20),
              
              // Test Card Info
              Card(
                color: Colors.blue[50],
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Test Card:',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        '4242 4242 4242 4242',
                        style: GoogleFonts.poppins(fontSize: 12),
                      ),
                      Text(
                        'Any future date / Any 3 digits',
                        style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            const Spacer(),

            // Payment Button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isProcessing ? null : _handlePayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4E6BFF),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: _isProcessing
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        _payAtVenue ? 'Register Without Payment' : 'Pay \$${widget.amount.toStringAsFixed(2)} & Register',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}