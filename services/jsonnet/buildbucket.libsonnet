local autoRollerTmpl = {
  execution_timeout_secs: 100 * 60,
  dimensions: ['os:Linux'],
  recipe: {
    name: 'fuchsia_roller',
    properties_j: [
      'poll_timeout_secs:5400',
      '$kitchen:{"git_auth": true}',
    ],
  },
};

local THIRD_PARTY_ROLLER_SERVICE_ACCOUNT =
  'third-party-roller@fuchsia-infra.iam.gserviceaccount.com';

local buildRoller = autoRollerTmpl {
  category: 'Build',
  name: 'build-roller',
  recipe+: {
    properties_j+: [
      'project:garnet',
      'remote:https://fuchsia.googlesource.com/garnet',
      'manifest:manifest/minimal',
      'import_in:manifest/garnet',
      'import_from:build',
    ]
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local buildtoolsRoller = autoRollerTmpl {
  category: 'Build',
  name: 'buildtools-roller',
  recipe+: {
    properties_j+: [
      'project:garnet',
      'remote:https://fuchsia.googlesource.com/garnet',
      'manifest:manifest/minimal',
      'import_in:manifest/garnet',
      'import_from:buildtools',
    ]
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local cobaltConfigRoller = autoRollerTmpl {
  category: 'Cobalt',
  name: 'cobalt-config-roller',
  recipe+: {
    properties_j+: [
      'project:garnet',
      'remote:https://fuchsia.googlesource.com/garnet',
      'manifest:manifest/minimal',
      'import_in:manifest/third_party',
      'import_from:cobalt_config',
    ]
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local makeLayerRoller(fromLayer, toLayer) = autoRollerTmpl {
  category: std.asciiUpper(fromLayer)[0] + fromLayer[1:],
  name: fromLayer + '-roller',
  recipe+: {
    properties_j+: [
      'project:' + toLayer,
      'remote:https://fuchsia.googlesource.com/' + toLayer,
      'manifest:manifest/' + toLayer,
      'import_in:manifest/' + toLayer,
      'import_from:' + fromLayer,
    ]
  },
  service_account: fromLayer + '-roller@fuchsia-infra.iam.gserviceaccount.com',
};

local garnetRoller = makeLayerRoller('garnet', 'peridot');
local peridotRoller =  makeLayerRoller('peridot', 'topaz');
local zirconRoller = makeLayerRoller('zircon', 'garnet');

local scriptsRoller = autoRollerTmpl {
  category: 'Scripts',
  name: 'scripts-roller',
  recipe+: {
    properties_j+: [
      'project:garnet',
      'remote:https://fuchsia.googlesource.com/garnet',
      'manifest:manifest/minimal',
      'import_in:manifest/garnet',
      'import_from:scripts',
    ]
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local dartFlutterRoller = autoRollerTmpl {
  category: 'Third Party',
  name: 'dart-flutter-roller',
  recipe+: {
    name: 'dart_flutter_roller',
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local dartPkgRoller = autoRollerTmpl {
  category: 'Third Party',
  name: 'dart-pkg-roller',
  recipe+: {
    properties_j+: [
      'project:topaz',
      'remote:https://fuchsia.googlesource.com/topaz',
      'manifest:manifest/minimal',
      'import_in:manifest/dart',
      'import_from:third_party/dart-pkg',
    ],
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local dartPkgUpdater = autoRollerTmpl {
  category: 'Third Party',
  name: 'dart-pkg-updater',
  recipe: {
    name: 'dart_pkg_roller',
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local makeGarnetThirdPartyRoller(name, import_from) = autoRollerTmpl {
  category: 'Third Party',
  name: name,
  recipe+: {
    properties_j+: [
      'project:garnet',
      'remote:https://fuchsia.googlesource.com/garnet',
      'manifest:manifest/minimal',
      'import_in:manifest/third_party',
      'import_from:' + import_from,
    ],
  },
  service_account: THIRD_PARTY_ROLLER_SERVICE_ACCOUNT,
};

local netstackRoller = makeGarnetThirdPartyRoller(
    'netstack-roller', 'third_party/netstack');

local crAngleRoller = makeGarnetThirdPartyRoller(
    'cr-angle-roller', 'third_party/angle');

local crCatapultRoller = makeGarnetThirdPartyRoller(
    'cr-catapult-roller', 'external/github.com/catapult-project/catapult');

local netstackRoller = makeGarnetThirdPartyRoller(
    'netstack-roller', 'third_party/netstack');

local syzkallerRoller = makeGarnetThirdPartyRoller(
    'syzkaller-roller', 'third_party/syzkaller');

{
  // TODO: Consider getting rid of local variables above and instantiate things
  // directly in the list.
  builders: [
    buildRoller,
    buildtoolsRoller,
    cobaltConfigRoller,
    crAngleRoller,
    crCatapultRoller,
    dartFlutterRoller,
    dartPkgRoller,
    dartPkgUpdater,
    garnetRoller,
    netstackRoller,
    peridotRoller,
    scriptsRoller,
    syzkallerRoller,
    zirconRoller,
  ],
}
