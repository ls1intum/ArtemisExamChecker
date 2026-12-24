#!/usr/bin/env python3
"""Creates the test data of the end-to-end tests on an empty Artemis server.

    setup-test-data.py [SERVER_URL]     (default: http://localhost:8080)

As artemis_admin, it creates an instructor and three students, a course with the instructor, and a real exam in the
course that the students are registered for. It uploads the room in e2e/exam-rooms and lets Artemis distribute the
students to its seats. At the end, it reads the exam as the instructor, the same way the app does.

The names must match ArtemisExamCheckE2ETests/E2EConfiguration.swift. Only the standard library is used, so the script
runs with the python3 of the Xcode command line tools.
"""

import io
import json
import pathlib
import sys
import time
import urllib.error
import urllib.request
import uuid
import zipfile
from datetime import datetime, timedelta, timezone

SERVER_URL = (sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8080").rstrip("/")
ROOMS_DIRECTORY = pathlib.Path(__file__).resolve().parent / "exam-rooms"

ADMIN = ("artemis_admin", "artemis_admin")
INSTRUCTOR = {"login": "e2e_instructor", "password": "e2e_instructor_password", "firstName": "E2E", "lastName": "Instructor"}
STUDENTS = [
    {"login": "e2e_student1", "password": "e2e_student1_password", "firstName": "Student", "lastName": "One", "registrationNumber": "E2E0000001"},
    {"login": "e2e_student2", "password": "e2e_student2_password", "firstName": "Student", "lastName": "Two", "registrationNumber": "E2E0000002"},
    {"login": "e2e_student3", "password": "e2e_student3_password", "firstName": "Student", "lastName": "Three", "registrationNumber": "E2E0000003"},
]
COURSE_TITLE = "E2E Course"
EXAM_TITLE = "E2E Exam"


class RequestFailed(Exception):
    pass


def request(method, path, token=None, json_body=None, multipart=None, expected=(200, 201)):
    """Sends a request and returns the decoded JSON answer, or None for an empty one."""
    headers = {"Accept": "application/json", "User-Agent": "artemis-examchecker-e2e-setup"}
    data = None
    if json_body is not None:
        data = json.dumps(json_body).encode()
        headers["Content-Type"] = "application/json"
    elif multipart is not None:
        boundary = uuid.uuid4().hex
        data = encode_multipart(multipart, boundary)
        headers["Content-Type"] = f"multipart/form-data; boundary={boundary}"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(SERVER_URL + path, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as response:
            status, body = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, body = error.code, error.read()
    if status not in expected:
        raise RequestFailed(f"{method} {path} answered {status}: {body.decode(errors='replace')[:2000]}")
    return json.loads(body) if body.strip() else None


def encode_multipart(parts, boundary):
    """parts: a list of (name, filename, content type, bytes)."""
    buffer = io.BytesIO()
    for name, filename, content_type, content in parts:
        buffer.write(f"--{boundary}\r\n".encode())
        disposition = f'form-data; name="{name}"' + (f'; filename="{filename}"' if filename else "")
        buffer.write(f"Content-Disposition: {disposition}\r\nContent-Type: {content_type}\r\n\r\n".encode())
        buffer.write(content)
        buffer.write(b"\r\n")
    buffer.write(f"--{boundary}--\r\n".encode())
    return buffer.getvalue()


def authenticate(username, password):
    answer = request("POST", "/api/core/public/authenticate?returnToken=true",
                     json_body={"username": username, "password": password, "rememberMe": False})
    return answer["access_token"]


def authenticate_admin():
    # Artemis reports to be ready before it created the internal admin, so the first logins can fail.
    for attempt in range(90):
        try:
            return authenticate(*ADMIN)
        except (RequestFailed, urllib.error.URLError, ConnectionError, TimeoutError) as error:
            last_error = error
            time.sleep(2)
    raise RequestFailed(f"Could not log in as {ADMIN[0]}: {last_error}")


def iso(date):
    return date.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")


def create_user(token, user):
    body = {
        "login": user["login"],
        "password": user["password"],
        "firstName": user["firstName"],
        "lastName": user["lastName"],
        "email": f"{user['login']}@example.com",
        "langKey": "en",
        "authorities": ["ROLE_USER"],
        # Without internal, Artemis does not store the password.
        "internal": True,
    }
    if "registrationNumber" in user:
        body["visibleRegistrationNumber"] = user["registrationNumber"]
    request("POST", "/api/account/admin/users", token, json_body=body)
    print(f"Created the user {user['login']}.")


def create_course(token, now):
    course = {
        "title": COURSE_TITLE,
        "shortName": "e2e" + uuid.uuid4().hex[:8],
        "semester": "E2E",
        "startDate": iso(now - timedelta(days=1)),
        "endDate": iso(now + timedelta(days=30)),
        "testCourse": True,
        "onlineCourse": False,
        "enrollmentEnabled": False,
        "accuracyOfScores": 1,
        "maxComplaints": 3,
        "maxTeamComplaints": 3,
        "maxComplaintTimeDays": 7,
        "maxRequestMoreFeedbackTimeDays": 7,
        "maxComplaintTextLimit": 2000,
        "maxComplaintResponseTextLimit": 2000,
        "timeZone": "Europe/Berlin",
        "courseInformationSharingConfiguration": "DISABLED",
    }
    answer = request("POST", "/api/admin/courses", token,
                     multipart=[("course", "blob", "application/json", json.dumps(course).encode())])
    print(f"Created the course {COURSE_TITLE} ({answer['id']}).")
    return answer["id"]


def create_exam(token, course_id, now):
    start = now + timedelta(minutes=30)
    end = start + timedelta(hours=2)
    exam = {
        "title": EXAM_TITLE,
        "examMode": "REAL",
        "examWithAttendanceCheck": True,
        # The exam list shows exams whose visible date is at most a week away.
        "visibleDate": iso(now - timedelta(hours=1)),
        "startDate": iso(start),
        "endDate": iso(end),
        "workingTime": int((end - start).total_seconds()),
        "examMaxPoints": 10,
        "numberOfExercisesInExam": 1,
        "numberOfCorrectionRoundsInExam": 1,
        "randomizeExerciseOrder": False,
        "gracePeriod": 30,
        "startText": "",
        "endText": "",
        "confirmationStartText": "",
        "confirmationEndText": "",
        "channelName": "e2e-exam",
    }
    answer = request("POST", f"/api/exam/courses/{course_id}/exams", token, json_body=exam)
    print(f"Created the exam {EXAM_TITLE} ({answer['id']}).")
    return answer["id"]


def rooms_zip():
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for room in sorted(ROOMS_DIRECTORY.glob("*.json")):
            archive.write(room, f"exam-rooms/{room.name}")
    return buffer.getvalue()


def distribute_students(token, course_id, exam_id):
    answer = request("POST", "/api/exam/rooms/admin/upload", token,
                     multipart=[("file", "exam-rooms.zip", "application/zip", rooms_zip())])
    print(f"Uploaded the rooms {answer.get('uploadedRoomNames')}.")
    exam_path = f"/api/exam/courses/{course_id}/exams/{exam_id}"
    rooms = request("GET", f"{exam_path}/rooms/distribution-data", token)
    room_numbers = {path.stem for path in ROOMS_DIRECTORY.glob("*.json")}
    room_ids = [room["id"] for room in rooms if room["roomNumber"] in room_numbers]
    if not room_ids:
        raise RequestFailed(f"The uploaded rooms are missing in the distribution data: {rooms}")
    request("POST", f"{exam_path}/distribute-registered-students?useOnlyDefaultLayouts=true&reserveFactor=0", token,
            json_body=room_ids)
    print(f"Distributed the students to the rooms {room_ids}.")


def main():
    print(f"Creating the test data on {SERVER_URL}.")
    admin = authenticate_admin()
    now = datetime.now(timezone.utc)

    for user in [INSTRUCTOR, *STUDENTS]:
        create_user(admin, user)

    course_id = create_course(admin, now)
    request("POST", f"/api/course/courses/{course_id}/instructors/{INSTRUCTOR['login']}", admin)
    print(f"Added {INSTRUCTOR['login']} as instructor of the course.")

    exam_id = create_exam(admin, course_id, now)
    registration = request("POST", f"/api/exam/courses/{course_id}/exams/{exam_id}/students", admin,
                           json_body=[{"login": s["login"], "registrationNumber": s["registrationNumber"]} for s in STUDENTS])
    if registration and (registration.get("notFoundStudents") or registration.get("rejectedStaff")):
        raise RequestFailed(f"Not every student was registered for the exam: {registration}")
    print(f"Registered {len(STUDENTS)} students for the exam.")

    distribute_students(admin, course_id, exam_id)

    # The instructor sees the exam with a seat for every student, as the app needs it.
    instructor = authenticate(INSTRUCTOR["login"], INSTRUCTOR["password"])
    exams = request("GET", "/api/exam/exams/active", instructor)
    if not any(exam["id"] == exam_id for exam in exams):
        raise RequestFailed(f"The instructor does not see the exam in the active exams: {exams}")
    information = request("GET", f"/api/exam/courses/{course_id}/exams/{exam_id}/attendance-checker-information", instructor)
    seats = {user["login"]: user.get("plannedLocation") for user in information["examUsersWithExamRoomAndSeat"]}
    missing = [s["login"] for s in STUDENTS if not (seats.get(s["login"]) or {}).get("seatName")]
    if missing:
        raise RequestFailed(f"These students have no seat: {missing} ({seats})")
    for login, location in sorted(seats.items()):
        print(f"  {login}: {location['roomNumber']}, seat {location['seatName']}")
    print("The test data is ready.")


if __name__ == "__main__":
    try:
        main()
    except RequestFailed as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(1)
