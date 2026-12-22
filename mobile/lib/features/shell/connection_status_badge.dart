import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';
import '../../core/theme/dsaialap_theme_ext.dart';
import '../mesh/mesh_cubit.dart';
import '../mesh/mesh_models.dart';
import '../settings/connection_priority.dart';
import '../settings/settings_cubit.dart';

enum LinkEngine { cloud, mesh, sim }

class ConnectionStatusBadge extends StatelessWidget {
  const ConnectionStatusBadge({super.key});

  static LinkEngine resolve({
    required ConnectionPriority priority,
    required MeshState mesh,
  }) {
    if (priority == ConnectionPriority.simOnly) return LinkEngine.sim;
    if (priority == ConnectionPriority.meshOnly || mesh.inCall || mesh.scanning) {
      return LinkEngine.mesh;
    }
    if (priority == ConnectionPriority.internetOnly) return LinkEngine.cloud;
    if (mesh.peers.any((p) => p.status == MeshPeerStatus.connected)) return LinkEngine.mesh;
    return LinkEngine.cloud;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return BlocBuilder<SettingsCubit, SettingsSnapshot>(
      builder: (context, settings) {
        return BlocBuilder<MeshCubit, MeshState>(
          builder: (context, mesh) {
            final engine = resolve(priority: settings.priority, mesh: mesh);
            final (color, icon, label) = switch (engine) {
              LinkEngine.cloud => (tokens.success, Icons.wifi, l10n.statusInternet),
              LinkEngine.mesh => (tokens.mesh, Icons.radar, l10n.statusOfflineMesh),
              LinkEngine.sim => (tokens.gsm, Icons.sim_card_outlined, l10n.statusSim),
            };
            return Semantics(
              label: label,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusPill),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: color),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
