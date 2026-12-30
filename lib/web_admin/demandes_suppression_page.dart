import 'package:flutter/material.dart';
import 'package:easylocation_mvp/widgets/admin/onglet_demandes_suppression_comptes.dart';
import 'package:easylocation_mvp/widgets/admin/onglet_demandes_suppression_proprietes.dart';

class DemandesSuppressionPage extends StatelessWidget {
  const DemandesSuppressionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: TabBar(
              labelColor: const Color(0xFF1E5D8F),
              unselectedLabelColor: Colors.grey,
              indicatorColor: const Color(0xFF1E5D8F),
              tabs: const [
                Tab(
                  icon: Icon(Icons.person_remove_alt_1),
                  text: 'Comptes',
                ),
                Tab(
                  icon: Icon(Icons.home_work_outlined),
                  text: 'Propriétés',
                ),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                OngletDemandesSuppressionComptes(),
                OngletDemandesSuppressionProprietes(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}