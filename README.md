# Online Library

Flask + MySQL app to add and view books.

## Run

1. `pip install -r requirements.txt`
2. Copy `.env.example` to `.env` and set the password
3. `python app.py`

## Test

`pytest -v`

## Deploy

Every push to `main` runs the tests, backs up the database to S3 and deploys to EC2.
See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for the AWS setup.
