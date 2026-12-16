import Link from "next/link";
import { LegalPageShell, Section } from "@/components/member/legal-page-shell";

export const metadata = {
  title: "Delete your account",
  description: "How to delete your AlumUnion member account, in the app, on the web or by email, and what is removed.",
};

const strong = { color: "var(--foreground)" };
const link = "font-semibold underline underline-offset-2";
const request =
  "mailto:privacy@alumunion.com?subject=" +
  encodeURIComponent("Delete my AlumUnion account") +
  "&body=" +
  encodeURIComponent(
    "Please delete my AlumUnion account.\n\nThe email address I signed up with:\nThe community (or communities) it is in:\n",
  );

export default function DeleteAccountPage() {
  return (
    <LegalPageShell title="Delete your account" effectiveDate="16 December 2026">
      <Section heading="1. In the AlumUnion app">
        <p>This is the quickest way. It takes effect straight away.</p>
        <ol className="list-decimal pl-5 space-y-1.5">
          <li>Open the AlumUnion app and sign in to the community you want to leave.</li>
          <li>Tap <strong style={strong}>More</strong>, then <strong style={strong}>Settings</strong>.</li>
          <li>Tap <strong style={strong}>Delete account</strong>.</li>
          <li>Read what will happen, type <strong style={strong}>DELETE</strong> and confirm.</li>
        </ol>
      </Section>

      <Section heading="2. On your community's website">
        <p>You don&apos;t need the app. This also takes effect straight away.</p>
        <ol className="list-decimal pl-5 space-y-1.5">
          <li>Sign in at your community&apos;s own address (the one you normally use).</li>
          <li>Open your <strong style={strong}>Profile</strong> and scroll to the bottom.</li>
          <li>Choose <strong style={strong}>Delete my account</strong>, type <strong style={strong}>DELETE</strong> and confirm.</li>
        </ol>
      </Section>

      <Section heading="3. If you can't sign in">
        <p>
          Email{" "}
          <a href={request} className={link} style={{ color: "var(--primary)" }}>privacy@alumunion.com</a>{" "}
          from the address you signed up with, and tell us which community the account is in. We may ask you to
          confirm it is you. We complete verified requests within 30 days and reply when it is done.
        </p>
      </Section>

      <Section heading="4. What is deleted">
        <ul className="list-disc pl-5 space-y-1.5">
          <li>Your name, email address, phone number, date of birth and student or member ID on your account;</li>
          <li>Your profile: work, location, bio, LinkedIn link, skills and interests, and your photo from your profile;</li>
          <li>Your place in the member directory and on the community map;</li>
          <li>Your private conversations and connection requests, and your list of blocked members;</li>
          <li>Your mentoring profile and requests, business listings and spotlights;</li>
          <li>Your group memberships, event RSVPs, pledges, badges and likes;</li>
          <li>Your notifications, notification settings, and the devices registered to receive them.</li>
        </ul>
        <p>Any monthly gift you set up is cancelled at the same time.</p>
      </Section>

      <Section heading="5. What is kept">
        <ul className="list-disc pl-5 space-y-1.5">
          <li>
            <strong style={strong}>Payments, orders and service requests</strong>, for your community&apos;s accounts and
            for Ghanaian financial record-keeping rules. Your name, email and photo are taken off them. An internal
            record number and your member number stay, so a receipt can still be traced;
          </li>
          <li>
            <strong style={strong}>Forum posts and class notes</strong>, because other members&apos; replies depend on
            them. They show as written by &quot;Former member&quot;. If a post itself contains something personal, email us
            and we will remove it;
          </li>
          <li>
            <strong style={strong}>Invitations you sent</strong>, without your name. The address of the person you invited
            belongs to them;
          </li>
          <li>
            <strong style={strong}>Copies in backups, security logs and file storage</strong> can remain for a period after
            deletion. They are not shown in the app or on the website. You can email us to ask for a specific file to be
            removed.
          </li>
        </ul>
      </Section>

      <Section heading="6. More than one community">
        <p>
          Each community is a separate account. Deleting one leaves the others as they are. To delete them all, repeat
          the steps in each, or email us and say so.
        </p>
        <p>
          For everything else about your data, read our{" "}
          <Link href="/privacy" className={link} style={{ color: "var(--primary)" }}>Privacy Policy</Link>.
        </p>
      </Section>
    </LegalPageShell>
  );
}
