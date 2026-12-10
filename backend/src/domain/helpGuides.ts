/**
 * The standard help guides that ship with the apps. Each is a few short steps that match the
 * screens word for word, plus a short screen recording where one exists (media/help/<slug>.mp4).
 * A school can swap in its own video, hide a guide, or add its own guides from the portal.
 */
export type Audience = 'parent' | 'teacher' | 'gate' | 'canteen' | 'office';
export const AUDIENCES: Audience[] = ['parent', 'teacher', 'gate', 'canteen', 'office'];

export interface BuiltInGuide {
  slug: string;
  audience: Audience;
  topic: string;
  title: string;
  summary: string;
  steps: string[];
}

export const BUILT_IN_GUIDES: BuiltInGuide[] = [
  // ── Parents ────────────────────────────────────────────────────────────────
  {
    slug: 'parent-tour',
    audience: 'parent',
    topic: 'Getting started',
    title: 'Find your way around the app',
    summary: 'A one-minute tour of the five tabs at the bottom of the screen.',
    steps: [
      'Home shows each of your children and any fees that are due.',
      'Tap a child to see their attendance, homework, gate times, canteen and profile.',
      'The round buttons on Home open Results, Homework, Attendance, Syllabus, the Calendar and Notices.',
      'Fees lists every fee voucher. Due ones are at the top.',
      'Messages is where you write to your child\'s teachers.',
      'Alerts collects every notice, absence and payment message. Account has the school\'s phone number, the app language and your password.',
    ],
  },
  {
    slug: 'pay-fees',
    audience: 'parent',
    topic: 'Fees',
    title: 'Pay school fees',
    summary: 'Pay a fee voucher from your phone with JazzCash, Easypaisa, Raast or a bank card.',
    steps: [
      'Tap Pay on the Home screen, or open the Fees tab and tap the voucher marked Due.',
      'Check the amount and the due date, then tap Pay now.',
      'Choose how you want to pay and confirm the payment in that app.',
      'Come back to this app. The voucher changes to Paid and you get a receipt in Alerts.',
      'Paying for brothers and sisters? Tap Pay all in one payment to pay every due voucher together.',
    ],
  },
  {
    slug: 'fee-voucher',
    audience: 'parent',
    topic: 'Fees',
    title: 'Understand your fee voucher',
    summary: 'See each charge and the brother-and-sister discount.',
    steps: [
      'Open the Fees tab and tap any voucher.',
      'Each charge (tuition, transport and so on) is listed with its amount, then the total and the balance due.',
      'If two or more of your children study here, the voucher says which child this is and how much you save with the sibling discount.',
      'Pay before the due date shown at the top.',
      'Paying at a bank or the office? Show the code at the bottom of the voucher, or quote the voucher number.',
      'Questions about a charge? Use Account, then Call the office.',
    ],
  },
  {
    slug: 'message-teacher',
    audience: 'parent',
    topic: 'Messages',
    title: 'Message a teacher',
    summary: 'Write to your child\'s class teacher and get a reply in the app.',
    steps: [
      'Open the Messages tab and tap New message.',
      'Choose your child, then the teacher you want to write to.',
      'Type your message, or tap one of the ready-made starters, and tap send.',
      'Sent changes to Seen when the teacher has read it.',
      'You get an alert when the teacher replies. Teachers usually answer during school hours.',
    ],
  },
  {
    slug: 'attendance',
    audience: 'parent',
    topic: 'Your child',
    title: 'Check attendance and gate times',
    summary: 'See if your child is in class, and when they arrived or got on the bus.',
    steps: [
      'On Home, tap your child, or tap the Attendance button.',
      'Class attendance shows this month at a glance. Tap it to see every day.',
      'Gate & bus lists the times your child\'s card was scanned at the gate or on the bus.',
      'If your child is marked absent you also get an alert straight away.',
    ],
  },
  {
    slug: 'results',
    audience: 'parent',
    topic: 'Your child',
    title: 'See results and report cards',
    summary: 'Marks, grades and teacher remarks for each exam.',
    steps: [
      'On Home, tap the Results button.',
      'Choose an exam to see each subject\'s marks, the grade and the teacher\'s remark.',
      'Results appear once the school publishes them. You get an alert when they do.',
    ],
  },
  {
    slug: 'homework',
    audience: 'parent',
    topic: 'Your child',
    title: 'Homework and syllabus',
    summary: 'What is due, and what the class is learning this term.',
    steps: [
      'On Home, tap the Homework button to see what is due for each child.',
      'Or tap your child: Homework due shows the next pieces of work. Tap See all for the full list.',
      'Tap the Syllabus button on Home to see the topics for each subject.',
      'You get an alert whenever a teacher sets new homework.',
    ],
  },
  {
    slug: 'profile-health',
    audience: 'parent',
    topic: 'Your child',
    title: 'Update health notes and emergency contacts',
    summary: 'Tell the school about allergies and who to call. It takes two minutes.',
    steps: [
      'On Home, tap your child, then tap Profile & health.',
      'Tap Edit next to Health (or Add health notes). Add allergies, the blood group, any condition or medicine, and your doctor.',
      'Tap Save. Teachers see allergies at the top of your child\'s profile.',
      'Under Emergency contacts, tap Edit to add up to six people, in the order the school should call them.',
      'Switch on Can collect from school only for people allowed to take your children home.',
    ],
  },
  {
    slug: 'canteen',
    audience: 'parent',
    topic: 'Canteen',
    title: 'Top up the canteen and set spending rules',
    summary: 'Give your child a canteen balance with limits you choose.',
    steps: [
      'On Home, tap your child and find Canteen balance.',
      'Tap Top up, choose an amount and pay.',
      'Tap Rules to set a daily spending limit and a PIN for bigger purchases.',
      'Every purchase shows under Canteen activity, with the time and the items.',
    ],
  },
  {
    slug: 'lost-card',
    audience: 'parent',
    topic: 'Canteen',
    title: 'Lost student card',
    summary: 'Block a lost card so nobody else can use it.',
    steps: [
      'On Home, tap your child and scroll to Student card.',
      'Tap Block lost card and confirm. The card stops working at once, at the gate and the canteen.',
      'Ask the school office for a new card.',
    ],
  },
  {
    slug: 'alerts',
    audience: 'parent',
    topic: 'Getting started',
    title: 'Alerts and the notice board',
    summary: 'Never miss a notice, holiday or message.',
    steps: [
      'The Alerts tab shows a number when something new arrives.',
      'Tap an alert to open it. Message alerts open the conversation.',
      'Tap the Notices button on Home to see every notice from the school and class teachers.',
      'Tap the Calendar button on Home for holidays, exams and meetings.',
    ],
  },
  {
    slug: 'password',
    audience: 'parent',
    topic: 'Getting started',
    title: 'Change your password or sign out',
    summary: 'Keep your account safe.',
    steps: [
      'Open the Account tab.',
      'Tap Change password, type your current password and the new one, and save.',
      'Tap Sign out if you are using someone else\'s phone.',
      'Forgot your password? Call the office from the Account tab.',
    ],
  },

  // ── Teachers ───────────────────────────────────────────────────────────────
  {
    slug: 'take-register',
    audience: 'teacher',
    topic: 'Classes',
    title: 'Take the class register',
    summary: 'Mark the whole class in under a minute.',
    steps: [
      'On the home screen, under My classes, tap your class. The Register tab opens.',
      'Children who scanned in at the gate are already marked present.',
      'Tap Absent, Late or Leave for the children who are not present.',
      'Tap Mark the other … present to fill in the rest.',
      'Tap Save register. Parents of absent children get an alert straight away.',
    ],
  },
  {
    slug: 'set-homework',
    audience: 'teacher',
    topic: 'Classes',
    title: 'Set homework',
    summary: 'Parents see it on their phone at once.',
    steps: [
      'Open your class and tap the Homework tab.',
      'Tap Set homework.',
      'Choose the subject, type the work and pick the due day.',
      'Tap Send to parents. You can remove homework you set by mistake.',
    ],
  },
  {
    slug: 'enter-marks',
    audience: 'teacher',
    topic: 'Exams',
    title: 'Enter exam marks',
    summary: 'Type marks for a subject and add report card remarks.',
    steps: [
      'Open your class and tap the Marks tab, then choose the exam.',
      'Tap Add subject, choose the subject and the total marks.',
      'Tap the subject and type each child\'s marks. Leave a box empty for an absent child.',
      'Tap Save marks. Under Class results, tap a name to write a remark for the report card.',
      'Parents see the results when the office publishes them.',
    ],
  },
  {
    slug: 'class-notice',
    audience: 'teacher',
    topic: 'Classes',
    title: 'Send a notice to class parents',
    summary: 'Reminders about trips, tests or things to bring.',
    steps: [
      'Open your class and tap the megaphone button at the top (Send a notice to parents).',
      'Type a short title and the notice.',
      'Tap Send notice. It goes on the parents\' notice board and they get an alert.',
    ],
  },
  {
    slug: 'reply-parents',
    audience: 'teacher',
    topic: 'Messages',
    title: 'Reply to parents',
    summary: 'Answer questions from your class parents.',
    steps: [
      'Tap Messages on the home screen. New messages show a number.',
      'Open a conversation and type your reply, or tap a quick reply.',
      'To start a conversation, tap Message a family and pick the child.',
      'The office can read conversations if there is ever a concern.',
    ],
  },
  {
    slug: 'health-notes',
    audience: 'teacher',
    topic: 'Classes',
    title: 'Allergies and health notes',
    summary: 'Know which children need care, and who to call.',
    steps: [
      'Open your class and tap the heart-and-cross button at the top (Health notes).',
      'Each card shows the child\'s allergies, conditions and medicines.',
      'Tap a card, or a child\'s name in the register, to open their profile.',
      'Tap the phone button next to a contact to call them.',
    ],
  },
  {
    slug: 'away-cover',
    audience: 'teacher',
    topic: 'Classes',
    title: 'Tell the office you will be away',
    summary: 'Report an absence, and see the lessons you cover for others.',
    steps: [
      'Tap My timetable on the home screen, then I will be away at the top.',
      'Choose Today, Next school day or Several days. Add a reason if you like: only the office sees it.',
      'Tap Tell the office. The office gives your lessons to teachers who are free.',
      'On those days your week shows each lesson crossed out, with who is covering it.',
      'When you cover a colleague\'s lesson, it shows in your week and on the home screen, marked Cover.',
    ],
  },

  // ── Gate & bus ─────────────────────────────────────────────────────────────
  {
    slug: 'gate-scan',
    audience: 'gate',
    topic: 'Scanning',
    title: 'Scan students at the gate or on the bus',
    summary: 'Every scan tells parents when their child arrived or left.',
    steps: [
      'On the home screen, tap Gate & bus attendance.',
      'Choose Arrived, Left, Boarded bus or Got off bus at the top.',
      'Check the place shown under it, for example Main gate. Tap it to change it.',
      'Hold the student card\'s QR code up to the camera. Green means done; red explains the problem.',
      'No internet? Keep scanning. Scans are saved and sent when the connection comes back.',
    ],
  },
  {
    slug: 'offline',
    audience: 'gate',
    topic: 'Scanning',
    title: 'Working without internet',
    summary: 'What happens to scans and sales while offline.',
    steps: [
      'The app keeps working without internet. The strip at the top of the screen shows when you are offline.',
      'Scans and sales are kept on the phone and sent automatically when the connection comes back.',
      'Tap the settings button (This device) to see what is waiting and tap Upload to send it now.',
      'If a record cannot be saved, the home screen shows it with the reason. Show it to the office.',
    ],
  },

  // ── Canteen ────────────────────────────────────────────────────────────────
  {
    slug: 'canteen-till',
    audience: 'canteen',
    topic: 'Canteen',
    title: 'Sell at the canteen till',
    summary: 'Charge a student\'s canteen balance with their card.',
    steps: [
      'On the home screen, tap Canteen till.',
      'Tap items to add them. Items with allergens show the allergen in red.',
      'Tap Charge and scan the student\'s card.',
      'If the app asks, the student types their PIN.',
      'Tap Next customer. If the balance or the daily limit is too low, the app says so.',
    ],
  },

  // ── Office (portal) ────────────────────────────────────────────────────────
  {
    slug: 'office-families',
    audience: 'office',
    topic: 'Families',
    title: 'Add a family and their children',
    summary: 'One family, one login for the parents, all the children together.',
    steps: [
      'Open Families and tap New admission. Brothers and sisters are grouped by the guardian\'s CNIC.',
      'Open the family and tap Add child for each child, with their class.',
      'The sibling discount is worked out for the family by itself.',
      'Issue and print each child\'s card from Students & cards.',
    ],
  },
  {
    slug: 'office-vouchers',
    audience: 'office',
    topic: 'Fees',
    title: 'Issue fee vouchers',
    summary: 'Make the month\'s vouchers for the whole school at once.',
    steps: [
      'Check the amounts in Fee setup and the percentage in Sibling discount.',
      'Open Fee vouchers, tap Generate vouchers and choose the month.',
      'Parents see the new vouchers in their app.',
      'Payments made in the app mark vouchers Paid by themselves. For cash, a cheque or a bank transfer, tap Record payment.',
    ],
  },
  {
    slug: 'office-results',
    audience: 'office',
    topic: 'Academics',
    title: 'Publish exam results',
    summary: 'From the teachers\' marks to report cards parents can see.',
    steps: [
      'Make the exam in Exams & results. Teachers then enter marks in the staff app.',
      'Check each class\'s marks and remarks.',
      'Tap Publish results. Parents get an alert and can see the report card.',
      'Change grade boundaries in Grading scale before publishing.',
    ],
  },
  {
    slug: 'office-cover',
    audience: 'office',
    topic: 'Academics',
    title: 'Arrange cover for an absent teacher',
    summary: 'Give an absent teacher\'s lessons to teachers who are free.',
    steps: [
      'Open Cover. Teachers who reported an absence in the staff app are already listed.',
      'Someone else away? Tap Mark a teacher away: choose the days, and the periods if it is not the whole day.',
      'For each lesson, pick a teacher from the list. Free teachers are listed best first.',
      'Or tap Fill all fairly: no one gets more than two covers a day.',
      'Cover teachers get an alert and see the lesson in their timetable. Print gives a cover sheet for the staff room.',
    ],
  },
  {
    slug: 'office-help',
    audience: 'office',
    topic: 'Help centre',
    title: 'Manage help guides and videos',
    summary: 'Add your school\'s own guides or videos for parents and staff.',
    steps: [
      'Open Help guides.',
      'To use your own video, tap a guide and paste a YouTube or other video link.',
      'Hide a guide that does not apply to your school.',
      'Tap New guide to add one, for example about uniform or bus routes.',
      'See which guides people found helpful in the Helpful column.',
    ],
  },
];

export const BUILT_IN_BY_SLUG = new Map(BUILT_IN_GUIDES.map((g) => [g.slug, g]));
