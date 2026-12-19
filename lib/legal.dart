import 'package:flutter/material.dart';
import 'l10n.dart';

const kOwner = 'Moaz Maklad';
const kCopyright = '© 2026 Moaz Maklad';
const kEmail = 'moaazhosam696@gmail.com';

String get copyrightLine =>
    L.t('$kCopyright. جميع الحقوق محفوظة.', '$kCopyright. All rights reserved.');

class _Sec {
  final String h, b;
  const _Sec(this.h, this.b);
}

List<_Sec> _privacy() => L.en
    ? const [
        _Sec('Who we are', 'AI Chat is developed and owned by Moaz Maklad ("the Developer"). This policy explains what data the app handles and why.'),
        _Sec('Data stored on your device', 'Your chats, settings, API keys, themes, downloaded local models and generated files are stored only on your device. We do not receive them.'),
        _Sec('Google sign-in', 'If you sign in with Google, the app receives your Google account ID, email, name and profile picture. When the user database is enabled, these items plus first/last sign-in time, number of sign-ins, app version, platform and language are stored in a database operated by the Developer on Cloudflare, to manage accounts and understand usage. Passwords are never received.'),
        _Sec('AI providers (third parties)', 'Your messages, attached files and images are sent to the AI provider you choose (for example OpenRouter, OpenAI, Groq, Gemini, or your own server). Your API keys are sent only to that provider as authentication. Those providers have their own privacy policies, and the Developer is not responsible for them. Do not send sensitive information you do not want shared with them.'),
        _Sec('Web, plugins and agent', 'When you use web mode or plugins (such as GitHub or hosting services), the app contacts those websites and services on your behalf and sends the data needed for the task you requested.'),
        _Sec('Permissions', 'The app asks only when a feature needs it: contacts and phone (calls on your request), files (reading/editing files you approve), notifications (update alerts), and installing apps (updates). Voice input uses your phone\'s speech recognition service (usually Google), and read-aloud uses your phone\'s text-to-speech engine.'),
        _Sec('Updates', 'The app checks the Developer\'s GitHub releases for new versions and may download them in the background. Installing always requires your approval.'),
        _Sec('Sharing', 'We do not sell your data and do not share it with advertisers. Data is shared only with the services you choose to use, and with infrastructure providers needed to run the user database (Cloudflare).'),
        _Sec('Your choices', 'You can sign out, delete chats and keys from the app, or uninstall it to remove all local data. To request deletion of your account record from the user database, email the Developer at moaazhosam696@gmail.com.'),
        _Sec('Children', 'The app is not intended for children under 13.'),
        _Sec('Changes', 'This policy may be updated with new app versions. Continued use means you accept the updated policy.'),
        _Sec('Contact', 'Questions, requests or data deletion: moaazhosam696@gmail.com'),
      ]
    : const [
        _Sec('من نحن', 'تطبيق AI Chat من تطوير وملكية Moaz Maklad ("المطوّر"). توضّح هذه السياسة البيانات التي يتعامل معها التطبيق ولماذا.'),
        _Sec('البيانات المخزّنة على جهازك', 'محادثاتك وإعداداتك ومفاتيح API والثيمات والنماذج المحلية المنزّلة والملفات المولّدة تُحفظ على جهازك فقط، ولا نستلمها.'),
        _Sec('تسجيل الدخول بحساب Google', 'عند تسجيل الدخول بحساب Google يستلم التطبيق معرّف الحساب والبريد والاسم وصورة الملف الشخصي. وعند تفعيل قاعدة بيانات المستخدمين تُحفظ هذه البيانات مع وقت أول وآخر دخول وعدد مرات الدخول وإصدار التطبيق والمنصة واللغة، في قاعدة بيانات يديرها المطوّر على Cloudflare، لإدارة الحسابات وفهم الاستخدام. لا نستلم كلمة مرور حسابك أبدًا.'),
        _Sec('مزوّدو الذكاء الاصطناعي (أطراف ثالثة)', 'تُرسل رسائلك والملفات والصور المرفقة إلى مزوّد الذكاء الاصطناعي الذي تختاره (مثل OpenRouter وOpenAI وGroq وGemini أو خادمك الخاص). وتُرسل مفاتيح API إلى ذلك المزوّد فقط للمصادقة. لهؤلاء المزوّدين سياسات خصوصية خاصة بهم ولا يتحمل المطوّر مسؤوليتها، فلا ترسل معلومات حساسة لا تريد مشاركتها معهم.'),
        _Sec('الويب والإضافات والوكيل', 'عند استخدام وضع الويب أو الإضافات (مثل GitHub وخدمات الاستضافة) يتصل التطبيق بتلك المواقع والخدمات نيابة عنك ويرسل البيانات اللازمة للمهمة التي طلبتها.'),
        _Sec('الصلاحيات', 'يطلب التطبيق الصلاحية عند حاجة الميزة فقط: جهات الاتصال والهاتف (إجراء مكالمات بطلبك)، والملفات (قراءة وتعديل ما توافق عليه)، والإشعارات (تنبيهات التحديث)، وتثبيت التطبيقات (التحديثات). الإدخال الصوتي يستخدم خدمة التعرّف على الكلام في هاتفك (غالبًا Google)، والقراءة بصوت عالٍ تستخدم محرّك تحويل النص إلى كلام في هاتفك.'),
        _Sec('التحديثات', 'يفحص التطبيق إصدارات المطوّر على GitHub وقد ينزّل التحديث في الخلفية، ويتطلب التثبيت موافقتك دائمًا.'),
        _Sec('المشاركة', 'لا نبيع بياناتك ولا نشاركها مع المعلنين. تُشارك البيانات فقط مع الخدمات التي تختار استخدامها، ومع مزوّد البنية اللازم لتشغيل قاعدة المستخدمين (Cloudflare).'),
        _Sec('خياراتك', 'يمكنك تسجيل الخروج وحذف المحادثات والمفاتيح من التطبيق، أو إزالة التطبيق لمسح كل البيانات المحلية. ولطلب حذف سجل حسابك من قاعدة المستخدمين راسل المطوّر على moaazhosam696@gmail.com.'),
        _Sec('الأطفال', 'التطبيق غير موجّه للأطفال دون 13 عامًا.'),
        _Sec('التغييرات', 'قد تُحدَّث هذه السياسة مع إصدارات جديدة، واستمرارك في الاستخدام يعني موافقتك على النسخة المحدّثة.'),
        _Sec('التواصل', 'للاستفسارات أو الطلبات أو حذف البيانات: moaazhosam696@gmail.com'),
      ];

List<_Sec> _terms() => L.en
    ? const [
        _Sec('Acceptance', 'By using AI Chat you agree to these terms. If you do not agree, do not use the app.'),
        _Sec('Ownership and copyright', 'The app, its design, code, icon and content are © 2026 Moaz Maklad. All rights reserved. You may not copy, modify, redistribute, sell, reverse-engineer or publish the app or any part of it without written permission from the owner, except where the law allows.'),
        _Sec('License', 'You receive a personal, non-exclusive, non-transferable, revocable license to install and use the app for lawful purposes.'),
        _Sec('Your own keys and providers', 'The app does not provide AI models. You connect your own providers and API keys, and you are responsible for their fees, limits and terms of use. Keep your keys secret.'),
        _Sec('AI output', 'AI answers may be wrong, incomplete or outdated. Verify important information, and do not rely on the app for medical, legal, financial or safety decisions.'),
        _Sec('Acceptable use', 'Do not use the app for anything illegal, to harm others, to violate others\' rights, to generate harmful or deceptive content, or to abuse any service you connect to it.'),
        _Sec('Actions on your device and accounts', 'Features such as editing files, opening apps, making calls, web tasks and plugins run only with your approval. You are responsible for what you approve and for the permissions you grant.'),
        _Sec('Third-party services', 'Third-party providers and websites are governed by their own terms. The Developer is not responsible for their availability, cost or content.'),
        _Sec('No warranty and liability', 'The app is provided "as is" without warranties. To the maximum extent permitted by law, the Developer is not liable for any loss or damage arising from using the app, including data loss.'),
        _Sec('Termination', 'You may stop using the app at any time. The Developer may suspend access for violations of these terms.'),
        _Sec('Changes and law', 'Terms may be updated with new versions; continued use means acceptance. These terms are governed by the laws applicable where the Developer resides. Contact: moaazhosam696@gmail.com'),
      ]
    : const [
        _Sec('القبول', 'باستخدامك AI Chat فإنك توافق على هذه الشروط. إن لم توافق فلا تستخدم التطبيق.'),
        _Sec('الملكية وحقوق النشر', 'التطبيق وتصميمه وكوده وأيقونته ومحتواه © 2026 Moaz Maklad. جميع الحقوق محفوظة. لا يجوز نسخ التطبيق أو أي جزء منه أو تعديله أو إعادة توزيعه أو بيعه أو فك هندسته أو نشره دون إذن كتابي من المالك، إلا فيما يسمح به القانون.'),
        _Sec('الترخيص', 'تُمنح ترخيصًا شخصيًا غير حصري وغير قابل للنقل وقابلًا للإلغاء لتثبيت التطبيق واستخدامه لأغراض مشروعة.'),
        _Sec('مفاتيحك ومزوّدوك', 'التطبيق لا يوفّر نماذج ذكاء اصطناعي. أنت تربط مزوّديك ومفاتيحك الخاصة وتتحمل رسومها وحدودها وشروط استخدامها. حافظ على سرّية مفاتيحك.'),
        _Sec('مخرجات الذكاء الاصطناعي', 'قد تكون إجابات الذكاء الاصطناعي خاطئة أو ناقصة أو قديمة. تحقق من المعلومات المهمة، ولا تعتمد على التطبيق في قرارات طبية أو قانونية أو مالية أو متعلقة بالسلامة.'),
        _Sec('الاستخدام المقبول', 'لا تستخدم التطبيق في أي نشاط غير قانوني، أو لإيذاء الآخرين أو انتهاك حقوقهم، أو لإنتاج محتوى ضار أو مضلّل، أو لإساءة استخدام أي خدمة تربطها به.'),
        _Sec('الإجراءات على جهازك وحساباتك', 'ميزات مثل تعديل الملفات وفتح التطبيقات وإجراء المكالمات ومهام الويب والإضافات تعمل بموافقتك فقط. أنت مسؤول عمّا توافق عليه وعن الصلاحيات التي تمنحها.'),
        _Sec('خدمات الأطراف الثالثة', 'المزوّدون والمواقع الخارجية تحكمها شروطها الخاصة، ولا يتحمل المطوّر مسؤولية توفّرها أو تكلفتها أو محتواها.'),
        _Sec('إخلاء الضمان والمسؤولية', 'يُقدَّم التطبيق "كما هو" دون ضمانات. وبأقصى حد يسمح به القانون لا يتحمل المطوّر مسؤولية أي خسارة أو ضرر ناتج عن استخدام التطبيق، بما في ذلك فقدان البيانات.'),
        _Sec('الإنهاء', 'يمكنك التوقف عن استخدام التطبيق في أي وقت، وللمطوّر تعليق الوصول عند مخالفة هذه الشروط.'),
        _Sec('التغييرات والقانون', 'قد تُحدَّث الشروط مع إصدارات جديدة، واستمرارك في الاستخدام يعني قبولها. تخضع هذه الشروط للقوانين المعمول بها في بلد إقامة المطوّر. للتواصل: moaazhosam696@gmail.com'),
      ];

class LegalPage extends StatelessWidget {
  final bool privacy;
  const LegalPage({super.key, required this.privacy});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final secs = privacy ? _privacy() : _terms();
    return Scaffold(
      appBar: AppBar(
        title: Text(privacy ? L.t('سياسة الخصوصية', 'Privacy Policy') : L.t('شروط الاستخدام', 'Terms of Use')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          for (var i = 0; i < secs.length; i++) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Text('${i + 1}. ${secs[i].h}', style: Theme.of(context).textTheme.titleMedium),
            ),
            Text(secs[i].b, style: TextStyle(height: 1.6, color: cs.onSurfaceVariant)),
          ],
          const SizedBox(height: 28),
          Center(child: Text(copyrightLine, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12))),
        ],
      ),
    );
  }
}

void openLegal(BuildContext c, {required bool privacy}) =>
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => LegalPage(privacy: privacy)));

/// روابط الشروط والخصوصية + سطر الحقوق (للأسفل في صفحة الدخول).
class LegalFooter extends StatelessWidget {
  final bool agree;
  const LegalFooter({super.key, this.agree = false});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (agree)
          Text(L.t('بالمتابعة أنت توافق على', 'By continuing you agree to the'), style: st, textAlign: TextAlign.center),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => openLegal(context, privacy: false),
              child: Text(L.t('شروط الاستخدام', 'Terms of Use'), style: const TextStyle(fontSize: 12)),
            ),
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => openLegal(context, privacy: true),
              child: Text(L.t('سياسة الخصوصية', 'Privacy Policy'), style: const TextStyle(fontSize: 12)),
            ),
          ],
        ),
        Text(copyrightLine, style: st, textAlign: TextAlign.center),
      ],
    );
  }
}
