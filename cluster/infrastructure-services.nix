{
  laplace.services = {
    music = {
      host = "apollo";
      settings = {
        domain = "music.dysthesis.com";
        sopsFile = ../system/secrets/apollo.yaml;
      };
    };
    books = {
      host = "apollo";
      settings.domain = "books.dysthesis.com";
    };
    suwayomi = {
      host = "apollo";
      settings.domain = "manga.dysthesis.com";
    };
    transmission = {
      host = "apollo";
      settings.domain = "torrents.dysthesis.com";
    };
    forgejo = {
      host = "hephaestus";
      settings = {
        domain = "git.dysthesis.com";
        frontendHost = "portunus";
      };
    };
    forgejo-runner = {
      host = "talos";
      settings = {
        instanceName = "talos";
        sopsFile = ../system/secrets/talos.yaml;
      };
    };
    observability = {
      host = "argus";
      settings = {
        domain = "observe.dysthesis.com";
        sopsFile = ../system/secrets/argus.yaml;
        expectedHosts = ["argus" "talos" "mneme" "mimir" "horos" "hermes" "charon" "loki" "hephaestus" "bifrost" "portunus"];
        writers = {
          talos = {
            certificateFingerprint = "bf7e47c79f283095d5c4675c8fbdf9be9e8b57c806a2e0583b9820cab1397034";
            role = "ci-runner";
            metricsPort = 8430;
          };
          mneme = {
            certificateFingerprint = "5510a6938727d9b1360f6481b915359a3ad028f486cedeae917ab3302d87d9bd";
            role = "photos";
            metricsPort = 8431;
          };
          mimir = {
            certificateFingerprint = "fa7365b4e32067bb3cda4bf091d8da397a01092b43c30ed2398f67d17e035d12";
            role = "apps";
            metricsPort = 8432;
          };
          horos = {
            certificateFingerprint = "7bd259022b7440a589a27716fbb4008b64686d66f71070a64311eb3e27a64f41";
            role = "notifications";
            metricsPort = 8433;
          };
          hermes = {
            certificateFingerprint = "44efa91be270f0179d193cd3913c881d55dda8c783c89377f409425325bf4385";
            role = "dns";
            metricsPort = 8434;
          };
          charon = {
            certificateFingerprint = "566364714879f02173145d77b35b329d1602f91bb5333a919bf676ca26e540d8";
            role = "exit";
            metricsPort = 8435;
          };
          loki = {
            certificateFingerprint = "e7c59c344159615ee66e3afb583aaf59d38a370413e078e2402311e9fd711bed";
            role = "game";
            metricsPort = 8436;
          };
          hephaestus = {
            certificateFingerprint = "9c254f686ca1fb96b6cc82e4216a5484df9f0808d96a2795095c1ac3e3695431";
            role = "git";
            metricsPort = 8437;
          };
          bifrost = {
            certificateFingerprint = "6ca0915346fdccfb656c6501bdcde1de53c7b94a69b9e5f8a84e9876498346ad";
            role = "control-plane";
            metricsPort = 8438;
          };
          portunus = {
            certificateFingerprint = "1aae3ff3d3c81f9c89bee547f00ce27348ceada96eeef5337564a7eeebc01a45";
            role = "edge";
            metricsPort = 8439;
          };
        };
      };
    };
    minecraft = {
      host = "loki";
      settings = {
        domain = "mc.dysthesis.com";
        autoStart = true;
        restart = "on-failure";
        motd = "Oops! All skill issues!";
      };
    };

    headscale = {
      host = "bifrost";
      settings = {
        domain = "headscale.dysthesis.com";
        frontendHost = "portunus";
        baseDomain = "tailnet.dysthesis.com";
        sopsFile = ../system/secrets/bifrost.yaml;
      };
    };
  };
}
