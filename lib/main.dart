import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const TalkWizAppsApp());
}

const green = Color(0xFF008751);
const lightGreen = Color(0xFFF0F4F1);

final db = FirebaseFirestore.instance;
final auth = FirebaseAuth.instance;

String phoneKey(String phone) =>
    phone.replaceAll(RegExp(r'[^0-9]'), '');

String normalizePhone(String value) {
  String phone = value.trim().replaceAll(RegExp(r'[\s()-]'), '');

  if (phone.startsWith('01') && phone.length == 11) {
    return '+880${phone.substring(1)}';
  }
  if (phone.startsWith('880')) return '+$phone';
  return phone;
}

String chatIdFor(String a, String b) {
  final ids = [a, b]..sort();
  return '${ids[0]}_${ids[1]}';
}

class TalkWizAppsApp extends StatelessWidget {
  const TalkWizAppsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TalkWizApps',
      theme: ThemeData(
        primaryColor: green,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(seedColor: green),
        appBarTheme: const AppBarTheme(
          backgroundColor: green,
          foregroundColor: Colors.white,
        ),
      ),
      home: StreamBuilder<User?>(
        stream: auth.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(color: green),
              ),
            );
          }
          if (snapshot.hasData) return const HomeScreen();
          return const PhoneLoginScreen();
        },
      ),
    );
  }
}

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final controller = TextEditingController(text: '+880');
  bool busy = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> sendOtp() async {
    final phone = normalizePhone(controller.text);

    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('দেশের কোডসহ সঠিক ফোন নম্বর দিন।')),
      );
      return;
    }

    setState(() => busy = true);

    try {
      await auth.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (credential) async {
          try {
            await auth.signInWithCredential(credential);
          } catch (e) {
            debugPrint('Automatic verification failed: $e');
          }
          if (mounted) setState(() => busy = false);
        },
        verificationFailed: (e) {
          if (!mounted) return;
          setState(() => busy = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message ?? 'OTP পাঠানো যায়নি')),
          );
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() => busy = false);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OTPScreen(
                verificationId: verificationId,
                phoneNumber: phone,
              ),
            ),
          );
        },
        codeAutoRetrievalTimeout: (_) {
          if (mounted) setState(() => busy = false);
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('সমস্যা হয়েছে: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phone Login')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.phone_android, size: 64, color: green),
            const SizedBox(height: 16),
            const Text(
              'ফোন নম্বর দিয়ে TalkWizApps-এ প্রবেশ করুন',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone number with country code',
                filled: true,
                fillColor: lightGreen,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: busy ? null : sendOtp,
                style: FilledButton.styleFrom(backgroundColor: green),
                child: busy
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Send OTP'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OTPScreen extends StatefulWidget {
  final String verificationId;
  final String phoneNumber;

  const OTPScreen({
    super.key,
    required this.verificationId,
    required this.phoneNumber,
  });

  @override
  State<OTPScreen> createState() => _OTPScreenState();
}

class _OTPScreenState extends State<OTPScreen> {
  final controller = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> verifyOtp() async {
    final code = controller.text.trim();

    if (code.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('৬ সংখ্যার OTP দিন')),
      );
      return;
    }

    setState(() => busy = true);

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: widget.verificationId,
        smsCode: code,
      );

      await auth.signInWithCredential(credential);

      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'OTP যাচাই ব্যর্থ হয়েছে')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify OTP')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${widget.phoneNumber} নম্বরে পাঠানো OTP দিন'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(labelText: '6-digit OTP'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: busy ? null : verifyOtp,
                style: FilledButton.styleFrom(backgroundColor: green),
                child: busy
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Verify & Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int currentIndex = 0;
  String selectedFilter = 'All';

  final titles = const ['TalkWizApps', 'Updates', 'Communities', 'Calls'];

  @override
  void initState() {
    super.initState();
    saveUserProfile();
  }

  Future<void> saveUserProfile() async {
    final user = auth.currentUser;
    final phone = user?.phoneNumber;

    if (user == null || phone == null) return;

    try {
      await db.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'phoneNumber': phone,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // merge:true রাখায় আগে সেভ করা নাম ও ছবি মুছে যাবে না।
      await db.collection('publicUsers').doc(phoneKey(phone)).set({
        'uid': user.uid,
        'phoneNumber': phone,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Profile save failed: $e');
    }
  }

  void openNewChat() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NewChatScreen()),
    );
  }

  void openSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SearchScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = auth.currentUser!;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          titles[currentIndex],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: openSearch,
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'Profile') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ProfileScreen(),
                  ),
                );
              } else if (value == 'Logout') {
                auth.signOut();
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const InfoScreen(
                      title: 'Settings',
                      message: 'Settings will be added later.',
                      icon: Icons.settings,
                    ),
                  ),
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Profile', child: Text('Profile')),
              PopupMenuItem(value: 'Settings', child: Text('Settings')),
              PopupMenuItem(value: 'Logout', child: Text('Log out')),
            ],
          ),
        ],
      ),
      body: IndexedStack(
        index: currentIndex,
        children: [
          buildChats(user.uid),
          const UpdatesScreen(),
          const CommunitiesScreen(),
          const CallsScreen(),
        ],
      ),
      floatingActionButton: currentIndex == 0
          ? FloatingActionButton(
              onPressed: openNewChat,
              backgroundColor: green,
              foregroundColor: Colors.white,
              tooltip: 'New chat',
              child: const Icon(Icons.add_comment),
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        selectedItemColor: green,
        unselectedItemColor: Colors.grey,
        currentIndex: currentIndex,
        type: BottomNavigationBarType.fixed,
        onTap: (index) => setState(() => currentIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Chats'),
          BottomNavigationBarItem(icon: Icon(Icons.update), label: 'Updates'),
          BottomNavigationBarItem(icon: Icon(Icons.groups), label: 'Communities'),
          BottomNavigationBarItem(icon: Icon(Icons.call), label: 'Calls'),
        ],
      ),
    );
  }

  Widget buildChats(String uid) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: InkWell(
            onTap: openSearch,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: lightGreen,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Row(
                children: [
                  Icon(Icons.search, color: Colors.grey),
                  SizedBox(width: 10),
                  Text('Search chats or people'),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              filterChip('All'),
              const SizedBox(width: 8),
              filterChip('Favourites ⭐️'),
              const SizedBox(width: 8),
              filterChip('Groups 👥'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: selectedFilter == 'Groups 👥'
              ? const Center(child: Text('No groups yet'))
              : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: db
                      .collection('chats')
                      .where('members', arrayContains: uid)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('চ্যাট লোড করা যায়নি। Rules পরীক্ষা করুন।'),
                      );
                    }

                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(color: green),
                      );
                    }

                    final docs = snapshot.data!.docs.toList();

                    docs.sort((a, b) {
                      final at = a.data()['updatedAt'] as Timestamp?;
                      final bt = b.data()['updatedAt'] as Timestamp?;
                      return (bt?.millisecondsSinceEpoch ?? 0)
                          .compareTo(at?.millisecondsSinceEpoch ?? 0);
                    });

                    if (docs.isEmpty) {
                      return const Center(
                        child: Text(
                          'No chats yet. নিচের + বাটনে চাপ দিন।',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        final data = doc.data();

                        final members =
                            List<String>.from(data['members'] ?? []);

                        final peerUid = members.firstWhere(
                          (id) => id != uid,
                          orElse: () => '',
                        );

                        final phones = Map<String, dynamic>.from(
                          data['memberPhones'] ?? {},
                        );

                        final peerPhone =
                            phones[peerUid]?.toString() ?? 'TalkWizApps user';

                        return ListTile(
                          leading: UserAvatar(phone: peerPhone),
                          title: UserDisplayName(
                            phone: peerPhone,
                            fallback: peerPhone,
                          ),
                          subtitle: Text(
                            data['lastMessage']?.toString() ?? 'Start chatting',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: peerUid.isEmpty
                              ? null
                              : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ChatScreen(
                                        chatId: doc.id,
                                        peerUid: peerUid,
                                        peerPhone: peerPhone,
                                      ),
                                    ),
                                  ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget filterChip(String label) {
    return ChoiceChip(
      label: Text(label),
      selected: selectedFilter == label,
      selectedColor: green,
      backgroundColor: lightGreen,
      labelStyle: TextStyle(
        color: selectedFilter == label ? Colors.white : Colors.black87,
      ),
      onSelected: (_) => setState(() => selectedFilter = label),
    );
  }
}

// ফোন নম্বর দিয়ে publicUsers থেকে সেভ করা নাম দেখায়।
class UserDisplayName extends StatelessWidget {
  final String phone;
  final String fallback;

  const UserDisplayName({
    super.key,
    required this.phone,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    if (phone.isEmpty || phone == 'TalkWizApps user') {
      return Text(fallback);
    }

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: db.collection('publicUsers').doc(phoneKey(phone)).get(),
      builder: (context, snapshot) {
        final name = snapshot.data?.data()?['displayName']?.toString().trim();

        return Text(
          name != null && name.isNotEmpty ? name : fallback,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}

// অন্য ব্যবহারকারীর publicUsers ডকুমেন্ট থেকে প্রোফাইল ছবি দেখায়।
class UserAvatar extends StatelessWidget {
  final String phone;
  final double radius;

  const UserAvatar({
    super.key,
    required this.phone,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    if (phone.isEmpty || phone == 'TalkWizApps user') {
      return CircleAvatar(
        radius: radius,
        backgroundColor: lightGreen,
        child: Icon(Icons.person, color: green, size: radius),
      );
    }

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: db.collection('publicUsers').doc(phoneKey(phone)).get(),
      builder: (context, snapshot) {
        final encoded = snapshot.data?.data()?['photoBase64']?.toString();

        if (encoded != null && encoded.isNotEmpty) {
          try {
            return CircleAvatar(
              radius: radius,
              backgroundColor: lightGreen,
              backgroundImage: MemoryImage(base64Decode(encoded)),
            );
          } catch (e) {
            debugPrint('Could not decode profile photo: $e');
          }
        }

        return CircleAvatar(
          radius: radius,
          backgroundColor: lightGreen,
          child: Icon(Icons.person, color: green, size: radius),
        );
      },
    );
  }
}

class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final controller = TextEditingController(text: '+880');
  bool busy = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> findUser() async {
    final phone = normalizePhone(controller.text);
    final me = auth.currentUser;

    if (me == null) return;

    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('সঠিক নম্বর দিন, যেমন +8801XXXXXXXXX'),
        ),
      );
      return;
    }

    if (phone == me.phoneNumber) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('নিজের নম্বরে চ্যাট শুরু করা যাবে না।')),
      );
      return;
    }

    setState(() => busy = true);

    try {
      final result =
          await db.collection('publicUsers').doc(phoneKey(phone)).get();

      if (!result.exists) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('এই নম্বরে TalkWizApps অ্যাকাউন্ট পাওয়া যায়নি।'),
          ),
        );
        return;
      }

      final data = result.data()!;
      final peerUid = data['uid'] as String?;
      final peerPhone = data['phoneNumber'] as String? ?? phone;

      if (peerUid == null || peerUid.isEmpty) {
        throw Exception('User profile is incomplete');
      }

      final id = chatIdFor(me.uid, peerUid);
      final chatRef = db.collection('chats').doc(id);

      await chatRef.set({
        'members': [me.uid, peerUid],
        'memberPhones': {
          me.uid: me.phoneNumber ?? '',
          peerUid: peerPhone,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            chatId: id,
            peerUid: peerUid,
            peerPhone: peerPhone,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ব্যবহারকারী খোঁজা যায়নি: $e')),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Chat')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.person_search, size: 64, color: green),
            const SizedBox(height: 16),
            const Text(
              'TalkWizApps-এ নিবন্ধিত ব্যক্তির ফোন নম্বর লিখুন',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone number with country code',
                filled: true,
                fillColor: lightGreen,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : findUser,
                style: FilledButton.styleFrom(backgroundColor: green),
                icon: const Icon(Icons.search),
                label: Text(busy ? 'Searching...' : 'Find user'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final String chatId;
  final String peerUid;
  final String peerPhone;

  const ChatScreen({
    super.key,
    required this.chatId,
    required this.peerUid,
    required this.peerPhone,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final controller = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> sendMessage() async {
    final text = controller.text.trim();
    final me = auth.currentUser;

    if (text.isEmpty || me == null || busy) return;

    setState(() => busy = true);
    controller.clear();

    try {
      final chatRef = db.collection('chats').doc(widget.chatId);

      await chatRef.set({
        'members': [me.uid, widget.peerUid],
        'memberPhones': {
          me.uid: me.phoneNumber ?? '',
          widget.peerUid: widget.peerPhone,
        },
        'lastMessage': text,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await chatRef.collection('messages').add({
        'senderId': me.uid,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      controller.text = text;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('মেসেজ পাঠানো যায়নি: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = auth.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            UserAvatar(phone: widget.peerPhone, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: UserDisplayName(
                phone: widget.peerPhone,
                fallback: widget.peerPhone,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => showInfo(context, 'Audio call'),
            icon: const Icon(Icons.call),
          ),
          IconButton(
            onPressed: () => showInfo(context, 'Video call'),
            icon: const Icon(Icons.videocam),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: me == null
                ? const Center(child: Text('Please log in again'))
                : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: db
                        .collection('chats')
                        .doc(widget.chatId)
                        .collection('messages')
                        .orderBy('createdAt')
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('মেসেজ লোড করা যায়নি। Rules পরীক্ষা করুন।'),
                        );
                      }

                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: green),
                        );
                      }

                      final docs = snapshot.data!.docs;

                      if (docs.isEmpty) {
                        return const Center(
                          child: Text(
                            'Your conversation starts here.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final data = docs[index].data();
                          final mine = data['senderId'] == me.uid;

                          return Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(12),
                              constraints: const BoxConstraints(maxWidth: 280),
                              decoration: BoxDecoration(
                                color: mine ? lightGreen : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(data['text']?.toString() ?? ''),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      onSubmitted: (_) => sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        filled: true,
                        fillColor: lightGreen,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: busy ? null : sendMessage,
                    style: IconButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = auth.currentUser?.uid;

    if (uid == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in again')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Search chats')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db
            .collection('chats')
            .where('members', arrayContains: uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Search unavailable'));
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: green),
            );
          }

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return const Center(child: Text('No chats yet'));
          }

          return ListView(
            children: docs.map((doc) {
              final data = doc.data();
              final members = List<String>.from(data['members'] ?? []);

              final peer = members.firstWhere(
                (id) => id != uid,
                orElse: () => '',
              );

              final phones = Map<String, dynamic>.from(
                data['memberPhones'] ?? {},
              );

              final phone = phones[peer]?.toString() ?? 'TalkWizApps user';

              return ListTile(
                leading: UserAvatar(phone: phone),
                title: UserDisplayName(
                  phone: phone,
                  fallback: phone,
                ),
                subtitle: Text(data['lastMessage']?.toString() ?? ''),
                onTap: peer.isEmpty
                    ? null
                    : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              chatId: doc.id,
                              peerUid: peer,
                              peerPhone: phone,
                            ),
                          ),
                        ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final nameController = TextEditingController();
  final picker = ImagePicker();

  bool loading = true;
  bool saving = false;
  String phone = '';
  String photoBase64 = '';

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    final user = auth.currentUser;

    if (user == null) {
      if (mounted) setState(() => loading = false);
      return;
    }

    phone = user.phoneNumber ?? '';

    try {
      final doc = await db.collection('users').doc(user.uid).get();
      final data = doc.data() ?? {};
      nameController.text = data['displayName']?.toString() ?? '';
      photoBase64 = data['photoBase64']?.toString() ?? '';
    } catch (e) {
      debugPrint('Profile load failed: $e');
    }

    if (mounted) setState(() => loading = false);
  }

  Future<void> choosePhoto() async {
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 256,
        maxHeight: 256,
        imageQuality: 40,
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();

      // Base64 করার পর ছবির ডেটা বড় হয়, তাই কাঁচা ছবির সীমা কম রাখা হয়েছে।
      if (bytes.length > 150 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ছবিটি এখনও বড়। আরও ছোট ছবি নির্বাচন করুন।'),
          ),
        );
        return;
      }

      if (!mounted) return;
      setState(() => photoBase64 = base64Encode(bytes));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ছবি নির্বাচন করা যায়নি: $e')),
      );
    }
  }

  Future<void> saveProfile() async {
    final user = auth.currentUser;
    final name = nameController.text.trim();

    if (user == null) return;

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('আপনার নাম লিখুন।')),
      );
      return;
    }

    if (name.length > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('নাম সর্বোচ্চ ৫০ অক্ষরের হতে পারবে।'),
        ),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final profile = <String, dynamic>{
        'uid': user.uid,
        'phoneNumber': phone,
        'displayName': name,
        'photoBase64': photoBase64,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // নিজের ব্যক্তিগত প্রোফাইল
      await db.collection('users').doc(user.uid).set(
        profile,
        SetOptions(merge: true),
      );

      // নাম ও ছবি অন্য ব্যবহারকারীদের দেখানোর জন্য
      if (phone.isNotEmpty) {
        await db.collection('publicUsers').doc(phoneKey(phone)).set({
          'uid': user.uid,
          'phoneNumber': phone,
          'displayName': name,
          'photoBase64': photoBase64,
        }, SetOptions(merge: true));
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('প্রোফাইলের নাম ও ছবি সেভ হয়েছে।'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('প্রোফাইল সেভ করা যায়নি: $e')),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ImageProvider? photo;

    if (photoBase64.isNotEmpty) {
      try {
        photo = MemoryImage(base64Decode(photoBase64));
      } catch (_) {
        photo = null;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: green),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 20),
                Center(
                  child: GestureDetector(
                    onTap: saving ? null : choosePhoto,
                    child: CircleAvatar(
                      radius: 58,
                      backgroundColor: lightGreen,
                      backgroundImage: photo,
                      child: photo == null
                          ? const Icon(
                              Icons.person,
                              size: 60,
                              color: green,
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton.icon(
                    onPressed: saving ? null : choosePhoto,
                    icon: const Icon(Icons.camera_alt, color: green),
                    label: const Text(
                      'প্রোফাইল ছবি নির্বাচন করুন',
                      style: TextStyle(color: green),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: nameController,
                  maxLength: 50,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'আপনার নাম',
                    prefixIcon: const Icon(Icons.person, color: green),
                    filled: true,
                    fillColor: lightGreen,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'ফোন নম্বর',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  phone.isEmpty ? 'নম্বর পাওয়া যায়নি' : phone,
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: saving ? null : saveProfile,
                    style: FilledButton.styleFrom(backgroundColor: green),
                    child: saving
                        ? const CircularProgressIndicator(
                            color: Colors.white,
                          )
                        : const Text('Save Profile'),
                  ),
                ),
              ],
            ),
    );
  }
}

class UpdatesScreen extends StatelessWidget {
  const UpdatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        Text(
          'Status updates',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 12),
        ListTile(
          leading: CircleAvatar(
            backgroundColor: green,
            child: Icon(Icons.add, color: Colors.white),
          ),
          title: Text('My status'),
          subtitle: Text('Status feature will be added later.'),
        ),
      ],
    );
  }
}

class CommunitiesScreen extends StatelessWidget {
  const CommunitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.groups, size: 64, color: green),
          const SizedBox(height: 12),
          const Text(
            'Communities',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('Group features will be added later.'),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => showInfo(context, 'New community'),
            icon: const Icon(Icons.add),
            label: const Text('New community'),
            style: FilledButton.styleFrom(backgroundColor: green),
          ),
        ],
      ),
    );
  }
}

class CallsScreen extends StatelessWidget {
  const CallsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: lightGreen,
          child: Icon(Icons.call, color: green),
        ),
        title: Text('No recent calls'),
        subtitle: Text('Calling feature will be added later.'),
      ),
    );
  }
}

class InfoScreen extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;

  const InfoScreen({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 64, color: green),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
void showInfo(BuildContext context, String feature) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        '$feature এখনও চালু হয়নি। এই সুবিধা পরে যোগ করা হবে।',
      ),
    ),
  );
}