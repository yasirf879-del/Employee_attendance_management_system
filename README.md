# Employee Attendance HR Database

HR-grade MySQL schema for employee attendance with shifts, logs, breaks, leave, policy-based rules, audits, and rebuild capability.

## Features
- Departments, employees, and user accounts
- Shifts and employee shift assignments (including overnight)
- Attendance logs with IN/OUT validation
- Daily attendance summary with statuses and calculations
- Break logging with overlap and duration validation
- Leave management with overlap protection and half-day support
- Policy-based grace minutes and minimum work minutes
- Audit trail for attendance changes
- Monthly summary view
- Attendance rebuild procedure for date ranges

## Requirements
- MySQL 8.0+

## Setup
1) Create the database and tables
2) Create triggers and procedures
3) (Optional) Load sample data and test calls


## Core Tables
- departments
- employees
- users
- shifts
- employee_shift_assignments
- attendance_logs
- attendance_days
- break_logs
- leave_requests
- attendance_policy
- policy_assignment
- attendance_audit

## Core Procedures
- log_attendance: validates IN/OUT sequence and records logs
- refresh_attendance_day: recomputes a daily summary
- manual_update_attendance: admin correction with audit context
- approve_leave: approves leave and refreshes attendance
- rebuild_attendance_range: recompute summaries for a date range

## Core Triggers
- trg_leave_overlap_insert / trg_leave_overlap_update
- trg_break_validate_insert / trg_break_validate_update
- trg_attendance_days_insert / trg_attendance_days_update

## Status Values (attendance_days)
- Present
- Late
- Absent
- Incomplete
- Short
- Leave
- Half-Leave
- Holiday
- Weekend

