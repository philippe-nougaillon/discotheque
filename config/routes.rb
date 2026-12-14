Rails.application.routes.draw do
  resource :session, only: %i[ new create destroy ]
  resource :registration, only: %i[ new create ]
  resources :passwords, param: :token, only: %i[ new create edit update ]

  resources :discs do
    collection do
      post :scan, to: "disc_scans#create"
      get :export, to: "disc_exports#show"
    end
    member do
      delete :purge_cover
      get :preview, to: "disc_previews#show"
    end
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  root "discs#index"
end
