from flask import Blueprint, jsonify, request
from .models import Movie, db

api_blueprint = Blueprint("movies_bp", __name__, url_prefix="/api/movies")


@api_blueprint.route("", methods=["GET"])
def get_movies():
    title = request.args.get("title")
    if title:
        movies = Movie.query.filter(Movie.title.ilike(f"%{title}%")).all()
        return jsonify(
            [
                {"id": movie.id, "title": movie.title, "description": movie.description}
                for movie in movies
            ]
        )
    else:
        movies = Movie.query.all()
        return jsonify(
            [
                {"id": movie.id, "title": movie.title, "description": movie.description}
                for movie in movies
            ]
        )


@api_blueprint.route("/<int:movie_id>", methods=["GET"])
def get_movie_by_id(movie_id):
    movie = Movie.query.get(movie_id)
    if not movie:
        return jsonify({"error": "No movie found"}), 404

    return jsonify(
        {"id": movie.id, "title": movie.title, "description": movie.description}
    )


@api_blueprint.route("", methods=["DELETE"])
def deleta_all_movies():
    num_deleted = db.session.query(Movie).delete()
    db.session.commit()
    return jsonify({"message": f"All movies Deleted."}), 200


@api_blueprint.route("/<int:movie_id>", methods=["DELETE"])
def delete_movie(movie_id):
    movie = Movie.query.get(movie_id)

    # Check if the movie exists
    if not movie:
        return jsonify({"error": "Movie not found"}), 404

    # Delete the movie and commit the change
    db.session.delete(movie)
    db.session.commit()
    return jsonify({"message": "Movie deleted successfully"}), 200


@api_blueprint.route("/<int:movie_id>", methods=["PUT"])
def update_movie(movie_id):
    data = request.get_json()  # Get the updated movie data
    movie = Movie.query.get(movie_id)

    # Check if the movie exists
    if not movie:
        return jsonify({"error": "Movie not found"}), 404

    # Update the movie fields if provided
    movie.title = data.get("title", movie.title)
    movie.description = data.get("description", movie.description)
    db.session.commit()
    return (
        jsonify(
            {"id": movie.id, "title": movie.title, "description": movie.description}
        ),
        200,
    )

@api_blueprint.route("", methods=["POST"])
def add_movies():
    data = request.get_json()

    if isinstance(data, list):
        movies = [
            Movie(title=movie["title"], description=movie.get("description", ""))
            for movie in data
        ]
        db.session.add_all(movies)
    else:
        if data["title"] == "" or data["description"] == "":
            return jsonify({"message": "check your request, empty fields!"}), 400

        new_movie = Movie(title=data["title"], description=data.get("description", ""))
        db.session.add(new_movie)

    db.session.commit()
    return jsonify({"message": "Movies added successfully!"}), 201
