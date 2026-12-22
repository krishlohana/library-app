import pytest

from app import create_app


@pytest.fixture
def client():
    # A temporary in-memory database, so tests never touch real data
    app = create_app({"TESTING": True, "SQLALCHEMY_DATABASE_URI": "sqlite:///:memory:"})
    return app.test_client()


@pytest.mark.parametrize("path", ["/", "/add", "/health"])
def test_pages_load(client, path):
    assert client.get(path).status_code == 200


def test_add_and_view_book(client):
    data = {"title": "Operating System Concepts", "author": "Silberschatz", "year": "2018"}
    response = client.post("/add", data=data, follow_redirects=True)
    assert response.status_code == 200
    assert b"Operating System Concepts" in response.data


def test_empty_title_is_rejected(client):
    response = client.post("/add", data={"title": "", "author": "Someone"})
    assert response.status_code == 400
