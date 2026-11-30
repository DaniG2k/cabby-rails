Rails.application.routes.draw do
  mount Cabby::Rails::RPC => "/_cabby"

  get "/login" => "sessions#create"
  get "/turbo" => "pages#turbo"
  post "/messages" => "messages#create"
end
