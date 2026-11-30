import pytest

from fraudlens.db import get_connection


@pytest.mark.slow
def test_model_checks_have_no_failures():
    conn = get_connection()
    conn.autocommit = True
    cursor = conn.cursor()
    cursor.execute("EXEC dq.usp_run_model_checks")
    rows = cursor.fetchall()
    conn.close()

    failures = [(r.check_name, r.expected_value, r.actual_value) for r in rows if r.status == "FAIL"]

    assert rows, "no checks were run"
    assert not failures, f"failed checks: {failures}"