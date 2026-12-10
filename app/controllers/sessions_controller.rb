class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> {
    redirect_to new_session_path, alert: "Trop de tentatives. Veuillez réessayer plus tard."
  }

  def new
    redirect_to root_path if authenticated?
  end

  def create
    if user = User.authenticate_by(params.permit(:email_address, :password))
      start_new_session_for user
      redirect_to after_authentication_url, notice: "Connexion réussie."
    else
      redirect_to new_session_path, alert: "Adresse e-mail ou mot de passe incorrect."
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other, notice: "Vous êtes maintenant déconnecté."
  end
end
