import { StrictMode, type ReactNode } from 'react';
import { createRoot } from 'react-dom/client';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import { session } from './lib/api';
import Layout from './components/Layout';
import Login from './pages/Login';
import Dashboard from './pages/Dashboard';
import Families from './pages/Families';
import FamilyDetail from './pages/FamilyDetail';
import Students from './pages/Students';
import StudentCard from './pages/StudentCard';
import Billing from './pages/Billing';
import Voucher from './pages/Voucher';
import Fees from './pages/Fees';
import SiblingDiscount from './pages/SiblingDiscount';
import Canteen from './pages/Canteen';
import Audit from './pages/Audit';
import Exams from './pages/Exams';
import ClassTeachers from './pages/ClassTeachers';
import Timetable from './pages/Timetable';
import Cover from './pages/Cover';
import SchoolCalendar from './pages/SchoolCalendar';
import NoticeBoard from './pages/NoticeBoard';
import Grading from './pages/Grading';
import Messages from './pages/Messages';
import StudentProfile from './pages/StudentProfile';
import ReportCards from './pages/ReportCards';
import HelpGuides from './pages/HelpGuides';
import './styles.css';

function RequireAuth({ children }: { children: ReactNode }) {
  return session.token ? <>{children}</> : <Navigate to="/login" replace />;
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <BrowserRouter>
      <Routes>
        <Route path="/login" element={<Login />} />
        <Route element={<RequireAuth><Layout /></RequireAuth>}>
          <Route index element={<Dashboard />} />
          <Route path="families" element={<Families />} />
          <Route path="families/:id" element={<FamilyDetail />} />
          <Route path="students" element={<Students />} />
          <Route path="students/:id" element={<StudentProfile />} />
          <Route path="students/:id/card" element={<StudentCard />} />
          <Route path="billing" element={<Billing />} />
          <Route path="vouchers/:id" element={<Voucher />} />
          <Route path="fees" element={<Fees />} />
          <Route path="sibling-discount" element={<SiblingDiscount />} />
          <Route path="canteen" element={<Canteen />} />
          <Route path="exams" element={<Exams />} />
          <Route path="class-teachers" element={<ClassTeachers />} />
          <Route path="timetable" element={<Timetable />} />
          <Route path="cover" element={<Cover />} />
          <Route path="calendar" element={<SchoolCalendar />} />
          <Route path="notices" element={<NoticeBoard />} />
          <Route path="grading" element={<Grading />} />
          <Route path="messages" element={<Messages />} />
          <Route path="exams/:examId/classes/:classId/report-cards" element={<ReportCards />} />
          <Route path="help" element={<HelpGuides />} />
          <Route path="audit" element={<Audit />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Route>
      </Routes>
    </BrowserRouter>
  </StrictMode>,
);
