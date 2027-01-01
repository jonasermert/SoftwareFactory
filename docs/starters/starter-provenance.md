# Test templates reproducibly

1. Create one [Isolated preview](starter-build.md) and choose **Save the run as proof**. The service reads the checksums again and saves the manifest on a project- and account-related basis.
2. Sort out the temporary preview and start again with unchanged parameters. Compare the origin card and export it as JSON.
3. For different SDKs, generator versions or parameters, the results are not directly comparable. Modified files in an otherwise identical output are a check job. Only then will it [Taking over the project](starter-publish.md).

The last ten saved runs per account, project, template version and package name remain in the local profile. The comparison view requires an active or adopted run. The export contains checksums and inputs, no source text. When changing the template, a new series begins.

The comparison checksum includes stable files, SDK revision, template digest, generator version and parameters. Local Android paths, Xcode environment files, IDE metadata and temporary build folders are separately in the manifest. The comparison checks the generated project structure and says nothing about the bit equality of later app builds.
