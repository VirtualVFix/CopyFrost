# Words in French

**Related**:

> [language-guide](../language-guide.md): planned languages and the wording rules of each  
> [localization](../localization.md): how a text gets into the app and when it's translated

The texts say vous, and commands are infinitives. Quotes are « » with a no-break space (U+00A0) inside, a no-break space stands before :, a narrow one (U+202F) before ; ! ?, and the apostrophe is ’.

## Words
| English | Translation | Note |
|---|---|---|
| History | historique | |
| item or record | élément | Not "enregistrement", which means capture or recording. |
| capture (save copies) | enregistrement / enregistrer | Also Save. A screenshot is "capture d’écran", so not "capture". |
| pause | pause | The button says "Pause", the state "En pause". |
| resume | reprendre | |
| lock | verrouiller | |
| unlock | déverrouiller | |
| protect | protéger | |
| protected | protégé | Agrees with its noun. |
| secret | secret | |
| reveal | révéler | "Afficher" would be read as a plain Show. |
| hide | masquer | |
| mask | masquer | Noun "masquage". Same verb as hide. |
| pin | épingler | |
| unpin | détacher | |
| pinned | épinglé | Agrees with its noun. |
| filter | filtre | |
| transform (noun) | transformation | |
| transform (verb) | transformer | |
| activity | activité | |
| set | ensemble | |
| category | catégorie | |
| Quick strip | barre rapide | |
| Peek | aperçu rapide | Plain "aperçu" is Preview. |
| Quick Look | - | No text in the app names it. Apple calls it "Coup d’œil" in macOS 15, so keep Peek apart from it. |
| side preview | aperçu latéral | |
| preview pane | volet d’aperçu | |
| list only | liste seule | |
| density | densité | |
| file proxy | référence | |
| row buttons | boutons de ligne | |
| expire | expirer | Noun "expiration". |
| cleanup | nettoyer | Noun "nettoyage". |
| plain text | texte brut | |
| setup | configuration | Verb "configurer". |
| Settings | Réglages | |
| notice | avis | |
| watched folder | dossier surveillé | |
| clipboard | presse-papiers | |
| screenshot | capture d’écran | |
| screen recording | enregistrement d’écran | "enregistrement de l’écran" is the macOS permission. |
| keyboard shortcut | raccourci clavier | |
| shortcut (a pinned filter or transform) | raccourci | |
| Bin | corbeille | |
| Copy | copier | |
| Paste | coller | |
| Delete | supprimer | |
| Remove | supprimer / retirer | "retirer" for taking items out of History in bulk, and in a few other places. |
| Clear | effacer | A selection is "Tout désélectionner". |
| Reset | réinitialiser | |
| restart (CopyFrost) | relancer | macOS says "Redémarrer" for the Mac. |
| Restore | rétablir | |
| Save | enregistrer | |
| Basic | base | |
| Custom | personnalisé | |
| Suggested | suggestions | |
| default | par défaut | |

## Keep in mind
- Plural forms are "one" and "other", and "one" also covers 0.
- Check gender and elision around values. A colon form avoids both: "Aperçu : %@", "Sélection : %lld". Names of buttons and choices go in « %@ ».
- Cancel and Undo are both "Annuler", as in macOS. The key hints of the editor stand side by side, so Undo is "Annuler la saisie" there. A size below 1,000 bytes ends in "o".
- "CopyFrost", "Ice Fold", "Finder", "Touch ID" and "Secure Enclave" stay as they are.
- Sample texts keep two fixed parts in English: "Prompt:" at the start and the line "## Format". A Terminal repair sample needs one of the ASCII marks . ! ? … : ) before a list number or bullet, or there's nothing left to repair.
- Open for a native speaker: nothing was listed. Canadian French hasn't been reviewed.
