///|
#derive(Eq, Debug)
pub(all) enum ElementKind {
  Person
  System
  Container
  Component
  Group
  External
  DeploymentNode
}

///|
#derive(Eq, Debug)
pub(all) enum LayoutDirection {
  TB
  LR
}

///|
#derive(Eq, Debug)
pub(all) enum ViewKind {
  Generic
  SystemLandscape
  SystemContext
  ContainerView
  ComponentView
  DeploymentView
}

///|
#derive(Eq, Debug)
pub(all) struct ElementStyle {
  background : String?
  stroke : String?
  text_color : String?
  shape : String?
}

///|
pub fn ElementStyle::empty() -> ElementStyle {
  { background: None, stroke: None, text_color: None, shape: None, }
}

///|
#derive(Eq, Debug)
pub(all) struct Element {
  id : String
  name : String
  kind : ElementKind
  technology : String
  description : String
  parent_id : String?
  tags : Array[String]
  style : ElementStyle
}

///|
pub fn Element::new(
  id : String,
  name : String,
  kind : ElementKind,
  technology~ : String = "",
  description~ : String = "",
  parent_id~ : String? = None,
  tags~ : Array[String] = [],
  style~ : ElementStyle = ElementStyle::empty(),
) -> Element {
  { id, name, kind, technology, description, parent_id, tags, style, }
}

///|
#derive(Eq, Debug)
pub(all) struct Relationship {
  source_id : String
  target_id : String
  label : String
  technology : String
  tags : Array[String]
}

///|
pub fn Relationship::new(
  source_id : String,
  target_id : String,
  label~ : String = "",
  technology~ : String = "",
  tags~ : Array[String] = [],
) -> Relationship {
  { source_id, target_id, label, technology, tags, }
}

///|
#derive(Eq, Debug)
pub(all) struct ViewSpec {
  id : String
  title : String
  view_kind : ViewKind
  scope_id : String?
  include_all : Bool
  includes : Array[String]
  excludes : Array[String]
  direction : LayoutDirection
}

///|
pub fn ViewSpec::new(
  id : String,
  title~ : String = "",
  view_kind~ : ViewKind = Generic,
  scope_id~ : String? = None,
  include_all~ : Bool = true,
  includes~ : Array[String] = [],
  excludes~ : Array[String] = [],
  direction~ : LayoutDirection = TB,
) -> ViewSpec {
  {
    id,
    title,
    view_kind,
    scope_id,
    include_all,
    includes,
    excludes,
    direction,
  }
}

///|
#derive(Debug)
pub(all) struct C4Model {
  title : String
  elements : Array[Element]
  relationships : Array[Relationship]
  views : Array[ViewSpec]
  tag_styles : Map[String, ElementStyle]
}

///|
pub fn C4Model::new(
  title~ : String = "",
  elements~ : Array[Element] = [],
  relationships~ : Array[Relationship] = [],
  views~ : Array[ViewSpec] = [],
  tag_styles~ : Map[String, ElementStyle] = Map([]),
) -> C4Model {
  { title, elements, relationships, views, tag_styles, }
}

///|
#derive(Debug)
pub(all) struct ResolvedView {
  id : String
  title : String
  direction : LayoutDirection
  elements : Array[Element]
  relationships : Array[Relationship]
}

///|
pub fn ElementKind::label(self : ElementKind) -> String {
  match self {
    Person => "Person"
    System => "Software System"
    Container => "Container"
    Component => "Component"
    Group => "Group"
    External => "External System"
    DeploymentNode => "Deployment Node"
  }
}
