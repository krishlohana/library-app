import os

from dotenv import load_dotenv
from flask import Flask, redirect, render_template, request, url_for
from flask_sqlalchemy import SQLAlchemy

load_dotenv()
db = SQLAlchemy()


class Book(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    title = db.Column(db.String(200), nullable=False)
    author = db.Column(db.String(120), nullable=False)
    year = db.Column(db.Integer)


def create_app(config=None):
    app = Flask(__name__)
    app.config["SQLALCHEMY_DATABASE_URI"] = os.getenv("DATABASE_URL", "sqlite:///library.db")
    # MySQL closes idle connections, so check each one before using it
    app.config["SQLALCHEMY_ENGINE_OPTIONS"] = {"pool_pre_ping": True}
    app.config.update(config or {})
    db.init_app(app)

    @app.get("/")
    def index():
        books = db.session.scalars(db.select(Book).order_by(Book.title)).all()
        return render_template("index.html", books=books)

    @app.route("/add", methods=["GET", "POST"])
    def add():
        error = None
        if request.method == "POST":
            title = request.form.get("title", "").strip()
            author = request.form.get("author", "").strip()
            year = request.form.get("year", "").strip()
            if not title or not author:
                error = "Enter both a title and an author."
            elif len(title) > 200 or len(author) > 120:
                error = "The title or author is too long."
            elif year and not (year.isdecimal() and 1 <= int(year) <= 2100):
                error = "Year must be a number from 1 to 2100."
            else:
                db.session.add(Book(title=title, author=author, year=int(year) if year else None))
                db.session.commit()
                return redirect(url_for("index"))
        return render_template("add.html", error=error), 400 if error else 200

    @app.get("/health")
    def health():
        return {"status": "ok"}

    with app.app_context():
        db.create_all()
    return app


if __name__ == "__main__":
    create_app().run(debug=True)
