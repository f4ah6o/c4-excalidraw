workspace "Internet Banking" "C4 model example in Structurizr DSL" {

  model {
    customer = person "Personal Banking Customer" "A customer of the bank"

    banking = softwareSystem "Internet Banking System" "Allows customers to view account info and make payments" {
      webapp = container "Web Application" "Delivers the static content and SPA" "TypeScript / React"
      api = container "API Application" "Provides Internet Banking functionality via JSON API" "Java / Spring Boot"
      db = container "Database" "Stores user registration and account data" "PostgreSQL"
    }

    mainframe = softwareSystem "Mainframe Banking System" "Stores all of the core banking information" "External"

    customer -> webapp "Visits" "HTTPS"
    webapp -> api "Makes API calls to" "JSON/HTTPS"
    api -> db "Reads from and writes to" "JDBC"
    api -> mainframe "Makes API calls to" "XML/HTTPS"
  }

  views {
    systemContext banking "SystemContext" "Internet Banking - System Context" {
      include *
      autoLayout tb
    }

    container banking "Containers" "Internet Banking - Containers" {
      include *
      autoLayout lr
    }

    styles {
      element "External" {
        background "#999999"
        color "#ffffff"
      }
    }
  }
}
