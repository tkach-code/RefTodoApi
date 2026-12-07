window.onload = function() {
  //<editor-fold desc="Changeable Configuration Block">

  // the following lines will be replaced by docker/configurator, when it runs in a docker-container
  window.ui = SwaggerUIBundle({
    url: "https://petstore.swagger.io/v2/swagger.json",
    dom_id: '#swagger-ui',
    deepLinking: true,
    presets: [
      SwaggerUIBundle.presets.apis,
      SwaggerUIStandalonePreset
    ],
    plugins: [
      SwaggerUIBundle.plugins.DownloadUrl
    ],
    layout: "StandaloneLayout"
  });

  //</editor-fold>

  // Demo project: fill in the gateway's demo API key (gateway/kong.yml) so "Try it out" works
  // without clicking Authorize. The key only becomes settable once the contract has loaded, so
  // retry until it is. Everything above this comment is rewritten by the image on startup;
  // this part is kept.
  const preauthorize = setInterval(function() {
    if (window.ui && window.ui.preauthorizeApiKey("ApiKey", "demo-api-key")) {
      clearInterval(preauthorize);
    }
  }, 200);
};
