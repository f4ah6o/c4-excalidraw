///|
test "convert LikeC4 model to valid Excalidraw JSON" {
  let src =
    #|specification {
    #|  element actor {
    #|    style { shape person }
    #|  }
    #|  element system
    #|  element container
    #|}
    #|
    #|model {
    #|  customer = actor 'Customer' 'A user of the platform'
    #|  cloud = system 'Cloud Platform' {
    #|    webapp = container 'Web App' 'Browser UI' 'React'
    #|    api = container 'API Server' 'Handles requests' 'Go'
    #|    db = container 'Database' 'Stores data' 'PostgreSQL'
    #|
    #|    webapp -> api 'Calls' 'HTTPS/JSON'
    #|    api -> db 'Reads/Writes' 'SQL'
    #|  }
    #|  customer -> cloud.webapp 'Uses' 'HTTPS'
    #|}
    #|
    #|views {
    #|  view index {
    #|    title 'Cloud Platform Overview'
    #|    include *
    #|  }
    #|  view cloud_detail of cloud {
    #|    title 'Cloud Containers'
    #|    include *
    #|    autoLayout LeftRight
    #|  }
    #|}
  let outputs = match @lib.convert_likec4(src) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(outputs.length(), 2)
  assert_eq(outputs[0].view_id, "index")
  assert_eq(outputs[1].view_id, "cloud_detail")
  // Verify valid JSON with Excalidraw v2 header
  for out in outputs {
    let parsed = @json.parse(out.excalidraw_json) catch {
      _ => fail("Invalid JSON emitted for view \{out.view_id}")
    }
    match parsed {
      Object(obj) => {
        assert_eq(obj.get("type"), Some(Json::string("excalidraw")))
        assert_eq(obj.get("version"), Some(Json::number(2.0)))
        match obj.get("elements") {
          Some(Array(els)) => assert_true(els.length() > 4)
          _ => fail("Missing elements array")
        }
      }
      _ => fail("Root JSON must be an object")
    }
  }
}

///|
test "convert Structurizr DSL to valid Excalidraw JSON" {
  let src =
    #|workspace "Internet Banking" "C4 model example" {
    #|  model {
    #|    user = person "Personal Banking Customer" "A customer of the bank"
    #|    banking = softwareSystem "Internet Banking System" "Allows customers to view accounts" {
    #|      webapp = container "Web Application" "Delivers static content" "TypeScript / React"
    #|      api = container "API Application" "Provides banking API" "Java / Spring Boot"
    #|      db = container "Database" "Stores user accounts" "PostgreSQL"
    #|    }
    #|    mainframe = softwareSystem "Mainframe Banking System" "Core banking system" "External"
    #|
    #|    user -> webapp "Visits" "HTTPS"
    #|    webapp -> api "Makes API calls" "JSON/HTTPS"
    #|    api -> db "Reads from and writes to" "JDBC"
    #|    api -> mainframe "Uses" "XML/HTTPS"
    #|  }
    #|
    #|  views {
    #|    systemContext banking "SystemContext" "System Context Diagram" {
    #|      include *
    #|      autoLayout tb
    #|    }
    #|    container banking "Containers" "Container Diagram" {
    #|      include *
    #|      autoLayout lr
    #|    }
    #|    styles {
    #|      element "External" {
    #|        background "#999999"
    #|        color "#ffffff"
    #|      }
    #|    }
    #|  }
    #|}
  let outputs = match @lib.convert_structurizr(src) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(outputs.length(), 2)
  assert_eq(outputs[0].view_id, "SystemContext")
  assert_eq(outputs[1].view_id, "Containers")
  // Verify view filtering
  let filtered = match
    @lib.convert_structurizr(src, view_filter=Some("Containers")) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(filtered.length(), 1)
  assert_eq(filtered[0].view_id, "Containers")
  let parsed = @json.parse(filtered[0].excalidraw_json) catch {
    _ => fail("Invalid JSON emitted")
  }
  match parsed {
    Object(obj) => {
      assert_eq(obj.get("type"), Some(Json::string("excalidraw")))
      assert_eq(obj.get("version"), Some(Json::number(2.0)))
    }
    _ => fail("Root JSON must be an object")
  }
}

///|
test "auto-detect format by extension and content" {
  assert_eq(@lib.detect_format("", filename="arch.c4"), LikeC4)
  assert_eq(@lib.detect_format("", filename="workspace.dsl"), Structurizr)
  assert_eq(@lib.detect_format("workspace \"Demo\" {}"), Structurizr)
  assert_eq(@lib.detect_format("model { a = system 'A' }"), LikeC4)
}
