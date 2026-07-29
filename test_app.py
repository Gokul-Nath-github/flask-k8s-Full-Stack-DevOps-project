import pytest
from app import app


@pytest.fixture
def client():
    app.testing = True
    with app.test_client() as c:
        yield c


def test_health_returns_200(client):
    res = client.get("/health")
    assert res.status_code == 200


def test_health_returns_ok_json(client):
    res = client.get("/health")
    assert res.get_json() == {"status": "ok"}


def test_index_returns_200(client):
    res = client.get("/")
    assert res.status_code == 200


def test_index_contains_hello(client):
    res = client.get("/")
    assert b"Hello from K8s!" in res.data


def test_index_contains_hostname(client):
    import socket
    res = client.get("/")
    assert socket.gethostname().encode() in res.data
